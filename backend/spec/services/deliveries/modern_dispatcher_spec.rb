require "rails_helper"

RSpec.describe "Phase 6 dispatch" do
  let(:now) { Time.utc(2026, 12, 8) }
  let(:delivery) { create(:delivery, :modern, work_due_at: now) }

  it "books each retry once, waits until due, then delivers with the same ID" do
    set_delivery_clock(now)
    allow(Deliveries::SafeRequestClient).to receive(:call).and_wrap_original do |_method, **args|
      expect(args[:headers]["X-HookRelay-Delivery-Id"]).to eq(delivery.id)
      expect(args[:before_send].call).to be(true)
      args[:on_close].call(Delivery.database_time)
      number = args[:headers]["X-HookRelay-Attempt"].to_i
      Deliveries::SafeRequestClient::Result.new(
        outcome: number == 3 ? "delivered" : "failed", http_status: number == 3 ? 200 : 503,
        observed_at: Delivery.database_time
      )
    end

    DeliveryJob.new.perform(delivery.id, delivery.application_id, 1)
    expect(delivery.reload.status).to eq("scheduled")
    first_due = delivery.work_due_at
    expect(first_due).to be_between(now + 15, now + 30)
    DeliveryJob.new.perform(delivery.id, delivery.application_id, 2)
    DeliveryJob.new.perform(delivery.id, delivery.application_id, 1)
    expect(delivery.attempts.count).to eq(1)

    set_delivery_clock(first_due)
    DeliveryJob.new.perform(delivery.id, delivery.application_id, 2)
    set_delivery_clock(delivery.reload.work_due_at)
    DeliveryJob.new.perform(delivery.id, delivery.application_id, 3)
    expect(delivery.reload.status).to eq("delivered")
    expect(delivery.attempts.order(:attempt_number).pluck(:http_status)).to eq([ 503, 503, 200 ])
  end
end
