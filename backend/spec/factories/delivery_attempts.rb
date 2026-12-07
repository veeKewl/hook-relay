FactoryBot.define do
  factory :delivery_attempt do
    delivery
    attempt_number { 1 }
    destination_url { delivery.destination_url }
    started_at { Time.current }

    trait :delivered do
      outcome { "delivered" }
      http_status { 200 }
      duration_ms { 150 }
      completed_at { Time.current }
    end

    trait :failed do
      outcome { "failed" }
      error_category { "http_error" }
      http_status { 500 }
      duration_ms { 150 }
      completed_at { Time.current }
    end
  end
end
