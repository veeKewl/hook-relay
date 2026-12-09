FactoryBot.define do
  factory :delivery do
    event
    webhook_endpoint { association(:webhook_endpoint, application: event.application) }
    application { event.application }
    status { "pending" }
    destination_url { webhook_endpoint.destination_url }

    trait :modern do
      engine_version { 6 }
      original_destination_revision { webhook_endpoint.destination_revision }
      policy_snapshot do
        { enabled: true, max_attempts: 5, initial_delay_seconds: 30, max_delay_seconds: 1800 }
      end
      work_generation { 1 }
      work_kind { "initial" }
      work_due_at { Delivery.database_time }
    end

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
