FactoryBot.define do
  factory :delivery do
    event
    webhook_endpoint { association(:webhook_endpoint, application: event.application) }
    application { event.application }
    status { "pending" }
    destination_url { webhook_endpoint.destination_url }

    trait :delivered do
      status { "delivered" }
      attempts_count { 1 }
    end

    trait :failed do
      status { "failed" }
      attempts_count { 1 }
    end
  end
end
