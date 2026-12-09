require "rails_helper"

RSpec.describe "Phase 6 concurrent job claims", committed_records: true do
  self.use_transactional_tests = false

  it "grants one authoritative attempt to duplicate jobs for the same generation" do
    delivery = create(:delivery, :modern)
    application = delivery.application
    workspace = application.workspace
    winners = with_database_threads(4) do
      Deliveries::ModernWork.new(delivery.id, application.id, delivery.work_generation).claim
    end

    expect(winners.compact.map(&:id)).to eq([ delivery.reload.current_attempt_id ])
    expect(delivery.attempts.count).to eq(1)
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
