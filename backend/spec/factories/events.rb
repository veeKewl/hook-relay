FactoryBot.define do
  factory :event do
    application
    event_type { "order.created" }
    payload { { "order_id" => "ord_1234" } }
    idempotency_key { nil }
    created_at { Time.current }
  end
end
