require "rails_helper"

RSpec.describe "Reliable delivery constraints", type: :model do
  it "provides application defaults and rejects an incomplete endpoint override" do
    endpoint = create(:webhook_endpoint)

    expect(endpoint.application.reload.attributes).to include(
      "retries_enabled" => true, "max_attempts" => 5,
      "initial_delay_seconds" => 30, "max_delay_seconds" => 1800
    )
    expect do
      WebhookEndpoint.transaction(requires_new: true) do
        endpoint.update_columns(retries_enabled: true)
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /webhook_endpoints_retry_policy/)
  end

  it "can store a durable scheduled delivery independently of Redis" do
    now = Time.utc(2026, 12, 8)
    set_delivery_clock(now)
    delivery = create(:delivery, engine_version: 6, original_destination_revision: 0,
      policy_snapshot: { enabled: true, max_attempts: 5, initial_delay_seconds: 30, max_delay_seconds: 1800 },
      status: "scheduled", work_kind: "automatic_retry", work_generation: 3,
      work_due_at: Delivery.database_time + 30.seconds, attempts_count: 3, automatic_attempts_count: 3)

    expect(delivery.reload).to have_attributes(status: "scheduled", work_due_at: now + 30.seconds)
  end
end
