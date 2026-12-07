require "rails_helper"

RSpec.describe Deliveries::Sweeper do
  let(:application) { create(:application) }
  let(:endpoint) { create(:webhook_endpoint, application: application) }
  let(:event) { create(:event, application: application) }

  def build_delivery(**attrs)
    Delivery.create!(event: event, webhook_endpoint: endpoint, application: application, destination_url: endpoint.destination_url, **attrs)
  end

  before { allow(DeliveryJob).to receive(:perform_async) }

  it "enqueues a pending delivery older than the grace period exactly once per 60s window across repeated ticks" do
    delivery = build_delivery(created_at: 1.minute.ago)

    described_class.send(:sweep)
    described_class.send(:sweep)

    expect(DeliveryJob).to have_received(:perform_async).with(delivery.id).once
  end

  it "does not enqueue a pending delivery still within the grace period" do
    build_delivery(created_at: Time.current)

    described_class.send(:sweep)

    expect(DeliveryJob).not_to have_received(:perform_async)
  end

  it "enqueues a stale processing delivery with attempts_count < 2" do
    delivery = build_delivery(status: "processing", attempts_count: 1, last_attempt_started_at: 1.hour.ago)

    described_class.send(:sweep)

    expect(DeliveryJob).to have_received(:perform_async).with(delivery.id)
  end

  it "force-fails a stale processing delivery already at attempts_count 2, enqueuing nothing" do
    delivery = build_delivery(status: "processing", attempts_count: 2, last_attempt_started_at: 1.hour.ago, current_attempt_id: SecureRandom.uuid)
    DeliveryAttempt.create!(delivery: delivery, attempt_number: 2, destination_url: delivery.destination_url, started_at: 1.hour.ago)

    described_class.send(:sweep)

    expect(delivery.reload.status).to eq("failed")
    expect(DeliveryJob).not_to have_received(:perform_async)
  end
end
