require "rails_helper"

RSpec.describe Deliveries::Recovery do
  let(:now) { Time.utc(2026, 12, 8) }
  let(:delivery) { create(:delivery, :modern, work_due_at: now) }
  let(:work) { Deliveries::ModernWork.new(delivery.id, delivery.application_id, 1) }

  it "fences a stale pre-authorization attempt and schedules at most one replacement" do
    set_delivery_clock(now)
    attempt = work.claim
    set_delivery_clock(now + 29)
    expect { described_class.reconcile(delivery) }.not_to change { delivery.reload.status }
    set_delivery_clock(now + 30)
    described_class.reconcile(delivery)
    expect(delivery.reload).to have_attributes(status: "scheduled", interruption_recovery_used: true,
      work_generation: 2)
    expect(attempt.reload.error_category).to eq("interrupted")
    expect(work.authorize(attempt)).to be_nil

    set_delivery_clock(delivery.work_due_at)
    recovery = Deliveries::ModernWork.new(delivery.id, delivery.application_id, 2).claim
    expect(recovery).to be_interruption_recovery
    set_delivery_clock(recovery.started_at + 30)
    described_class.reconcile(delivery)
    expect(delivery.reload).to have_attributes(status: "failed", last_failure_reason: "outcome_unknown",
      work_due_at: nil)
  end

  it "keeps an authorized expired send unresolved until its verified closure" do
    set_delivery_clock(now)
    attempt = work.claim
    work.authorize(attempt)
    set_delivery_clock(now + 90)
    described_class.reconcile(delivery)

    expect(delivery.reload).to have_attributes(status: "failed", unresolved_send_attempt_id: attempt.id)
    expect(Deliveries::ReplayEligibility.reason(delivery)).to eq("unresolved_send")
    Deliveries::AttemptFinalizer.record_closure(attempt)
    expect(delivery.reload).to have_attributes(status: "failed", unresolved_send_attempt_id: nil, work_due_at: nil)
    expect(attempt.reload.error_category).to eq("interrupted")
    expect(Deliveries::ReplayEligibility.reason(delivery)).to be_nil
  end

  it "invalidates a booked automatic retry when the destination is edited and restored" do
    set_delivery_clock(now)
    attempt = work.claim
    work.authorize(attempt)
    response = Deliveries::SafeRequestClient::Result.new(outcome: "failed", http_status: 503, observed_at: now)
    Deliveries::AttemptFinalizer.complete(attempt, response)
    delivery.reload
    endpoint = delivery.webhook_endpoint
    endpoint.update!(destination_url: "https://example.com/changed")
    endpoint.update!(destination_url: delivery.destination_url)
    set_delivery_clock(delivery.work_due_at)

    expect(Deliveries::ModernWork.new(delivery.id, delivery.application_id, 2).claim).to be_nil
    expect(delivery.reload).to have_attributes(status: "failed", last_failure_reason: "destination_changed")
    expect(delivery.attempts.count).to eq(1)
  end
end

RSpec.describe "Phase 6 sweep handoff" do
  it "finds ten durable due intents admitted during an unavailable enqueue" do
    now = Time.utc(2026, 12, 8)
    set_delivery_clock(now)
    application = create(:application)
    endpoint = create(:webhook_endpoint, application: application)
    rows = Array.new(10) do
      create(:delivery, :modern, event: create(:event, application: application), webhook_endpoint: endpoint,
        work_due_at: now)
    end

    allow(DeliveryJob).to receive(:perform_async).and_raise(ConnectionPool::TimeoutError)
    Deliveries::Sweeper.dispatch
    expect(rows.map { |row| row.reload.work_due_at }.uniq).to eq([ now ])
    observed = []
    allow(DeliveryJob).to receive(:perform_async) do |id, tenant, generation|
      observed << id
      Deliveries::ModernWork.new(id, tenant, generation).claim
      "queued"
    end
    Deliveries::Sweeper.dispatch

    expect(observed).to match_array(rows.map(&:id))
    expect(rows.map { |row| row.reload.attempts_count }).to all(eq(1))
  end
end
