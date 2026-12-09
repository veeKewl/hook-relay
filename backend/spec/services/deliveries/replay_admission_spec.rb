require "rails_helper"

RSpec.describe Deliveries::ReplayAdmission do
  it "resumes unfinished items without changing admission receipts" do
    workspace = create(:workspace)
    application = create(:application, workspace:)
    deliveries = Array.new(2) do
      create(:delivery, :failed, event: create(:event, application: application), failure_generation: 1)
    end
    confirmation = Deliveries::ReplayConfirmation.new(workspace)
    preview = confirmation.preview(deliveries.map(&:id))
    inputs = [ preview.fetch(:confirmation_id), preview.fetch(:confirmation_token), [] ]
    ids = confirmation.register(*inputs)
    admitted = described_class.new(workspace).call([ ids.first ]).sole
    second = DeliveryReplayItem.find(ids.last).delivery
    second.webhook_endpoint.update!(status: "disabled")

    expect(confirmation.register(*inputs)).to eq(ids)
    results = described_class.new(workspace).call(ids)
    expect(results.first).to have_attributes(id: admitted.id, accepted_at: admitted.accepted_at,
      admission_status: "accepted")
    expect(results.last).to have_attributes(admission_status: "refused", refusal_reason: "endpoint_inactive")
    expect(DeliveryReplayItem.where(workspace:).where.not(accepted_at: nil).count).to eq(1)
  end
end

RSpec.describe "Concurrent replay confirmation", committed_records: true do
  self.use_transactional_tests = false

  it "admits one receipt and one work generation when ten callers submit the same confirmation" do
    delivery = create(:delivery, :failed, failure_generation: 1)
    application = delivery.application
    workspace = application.workspace
    now = Time.current
    delivery.update!(first_terminal_failure_at: now, last_terminal_failed_at: now)
    preview = Deliveries::ReplayConfirmation.new(workspace).preview([ delivery.id ])

    receipts = with_database_threads(10) do
      owned_workspace = Workspace.find(workspace.id)
      ids = Deliveries::ReplayConfirmation.new(owned_workspace).register(
        preview.fetch(:confirmation_id), preview.fetch(:confirmation_token), []
      )
      Deliveries::ReplayAdmission.new(owned_workspace).call(ids).sole.id
    end

    expect(receipts.uniq).to eq([ delivery.replay_items.sole.id ])
    expect(delivery.reload).to have_attributes(status: "pending", work_generation: 1)
    expect(delivery.attempts.count).to eq(0)
  ensure
    if application
      application.deliveries.destroy_all
      application.events.destroy_all
      application.webhook_endpoints.destroy_all
      application.destroy!
      workspace.destroy!
    end
  end
end

RSpec.describe "Replay rolling limits" do
  def confirm(workspace, delivery)
    confirmation = Deliveries::ReplayConfirmation.new(workspace)
    preview = confirmation.preview([ delivery.id ])
    ids = confirmation.register(preview.fetch(:confirmation_id), preview.fetch(:confirmation_token), [])
    Deliveries::ReplayAdmission.new(workspace).call(ids).sole
  end

  def accept_history(delivery, first:, at:)
    5.times do |offset|
      create(:delivery_replay_item, delivery: delivery, expected_failure_generation: first + offset,
        accepted_at: at, result_at: at, admission_status: "accepted", execution_status: "failed",
        execution_failure_reason: "permanent_failure", destination_url: delivery.destination_url)
    end
  end

  it "counts only replay acceptances in the current hour for a delivery" do
    now = Time.utc(2026, 12, 8)
    set_delivery_clock(now)
    delivery = create(:delivery, :failed, failure_generation: 6)
    workspace = delivery.application.workspace
    accept_history(delivery, first: 1, at: now)
    expect(confirm(workspace, delivery).refusal_reason).to eq("delivery_rate_limit")

    set_delivery_clock(now + 1.hour)
    expect(confirm(workspace, delivery).admission_status).to eq("accepted")
  end

  it "shares the workspace cap across applications" do
    now = Time.utc(2026, 12, 8)
    set_delivery_clock(now)
    application = create(:application)
    workspace = application.workspace
    endpoint = create(:webhook_endpoint, application: application)
    20.times do
      delivery = create(:delivery, :failed, event: create(:event, application: application),
        webhook_endpoint: endpoint, failure_generation: 6)
      accept_history(delivery, first: 1, at: now)
    end
    other_application = create(:application, workspace: workspace)
    candidate = create(:delivery, :failed, event: create(:event, application: other_application), failure_generation: 1)
    expect(confirm(workspace, candidate).refusal_reason).to eq("workspace_rate_limit")
    expect(candidate.reload.work_due_at).to be_nil
  end
end
