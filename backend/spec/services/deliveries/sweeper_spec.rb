require "rails_helper"

RSpec.describe Deliveries::Sweeper do
  before { allow(DeliveryJob).to receive(:perform_async) }

  it "rediscovers pending deliveries after an unsuccessful or lost enqueue" do
    delivery = create(:delivery)
    allow(DeliveryJob).to receive(:perform_async).with(delivery.id).and_raise(IOError, "unavailable")

    described_class.dispatch
    described_class.dispatch
    expect(DeliveryJob).to have_received(:perform_async).with(delivery.id).once

    delivery.update_columns(last_enqueued_at: 16.seconds.ago)
    allow(DeliveryJob).to receive(:perform_async).with(delivery.id).and_return("queued")
    described_class.dispatch
    expect(DeliveryJob).to have_received(:perform_async).with(delivery.id).twice
  end

  it "enqueues a stale delivery only when the predecessor can be fenced" do
    delivery = create(:delivery)
    Delivery.claim(delivery.id)
    delivery.update_columns(last_attempt_started_at: 31.seconds.ago)

    described_class.dispatch
    expect(DeliveryJob).to have_received(:perform_async).with(delivery.id).once
  end

  it "does not dispatch recovery for a stale delivery without its own attempt" do
    missing_attempt = create(:delivery, status: "processing", attempts_count: 1,
      last_attempt_started_at: 31.seconds.ago)
    another_attempt_id = Delivery.claim(create(:delivery).id)

    expect {
      Delivery.transaction(requires_new: true) {
        missing_attempt.update_columns(current_attempt_id: another_attempt_id) }
    }.to raise_error(ActiveRecord::InvalidForeignKey)

    described_class.dispatch
    expect(DeliveryJob).not_to have_received(:perform_async).with(missing_attempt.id)
  end

  context "with a blocked Redis call" do
    self.use_transactional_tests = false

    it "expires an uncertain sender on its database-only pass" do
      pending = create(:delivery)
      stale = create(:delivery, application: pending.application,
        event: create(:event, application: pending.application), webhook_endpoint: pending.webhook_endpoint)
      attempt_id = Delivery.claim(stale.id)
      Delivery.authorize_send(stale.id, attempt_id)
      stale.update_columns(last_attempt_started_at: 91.seconds.ago)
      entered = Queue.new
      release = Queue.new
      allow(DeliveryJob).to receive(:perform_async).with(pending.id) do
        entered << true
        release.pop
      end

      thread = Thread.new { described_class.dispatch }
      Timeout.timeout(5) { entered.pop }
      described_class.expire

      expect(stale.reload.status).to eq("failed")
      expect(stale.attempts.sole.error_category).to eq("interrupted")
      expect(DeliveryJob).not_to have_received(:perform_async).with(stale.id)
    ensure
      release&.push(true)
      thread&.join
      if pending
        app = pending.application
        workspace = app.workspace
        app.deliveries.destroy_all
        app.events.destroy_all
        app.webhook_endpoints.destroy_all
        app.destroy!
        workspace.destroy!
      end
    end
  end
  it "does not start either delivery loop before migrations are applied" do
    allow(ActiveRecord::Migration).to receive(:check_all_pending!).and_raise(ActiveRecord::PendingMigrationError)
    expect(described_class).not_to receive(:start!)

    expect { described_class.start_after_schema_check! }
      .to raise_error(ActiveRecord::PendingMigrationError, /docker compose exec backend bin\/rails db:migrate/)
  end

  it "releases a cancelled enqueue on the same sweep so it can be retried on the next one" do
    delivery = create(:delivery)
    allow(DeliveryJob).to receive(:perform_async).with(delivery.id).and_return(nil, "queued")

    described_class.dispatch
    expect(delivery.reload.last_enqueued_at).to be_nil
    described_class.dispatch
    expect(DeliveryJob).to have_received(:perform_async).with(delivery.id).twice
    expect(delivery.reload.last_enqueued_at).to be_present
  end

  it "does not clear a newer reservation when the original enqueue failed before checkout" do
    delivery = create(:delivery)
    newer_reservation = Delivery.database_time + 1.second
    allow(DeliveryJob).to receive(:perform_async).with(delivery.id) do
      delivery.update_columns(last_enqueued_at: newer_reservation)
      raise ConnectionPool::TimeoutError, "checkout timed out"
    end

    described_class.dispatch
    expect(delivery.reload.last_enqueued_at).to eq(newer_reservation)
    described_class.dispatch
    expect(DeliveryJob).to have_received(:perform_async).with(delivery.id).once
  end

  it "orders expired attempts by their deadlines rather than their start times" do
    stub_const("Deliveries::Sweeper::BATCH_SIZE", 1)
    initial = create(:delivery, status: "processing", attempts_count: 1, last_attempt_started_at: 100.seconds.ago)
    recovery = create(:delivery, status: "processing", attempts_count: 2, last_attempt_started_at: 60.seconds.ago)

    described_class.expire
    expect(recovery.reload.status).to eq("failed")
    expect(initial.reload.status).to eq("processing")

    described_class.expire
    expect(initial.reload.status).to eq("failed")
  end
end
