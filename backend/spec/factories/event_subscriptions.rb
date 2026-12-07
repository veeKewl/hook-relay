FactoryBot.define do
  factory :event_subscription do
    webhook_endpoint
    event_type { "order.created" }
  end
end
