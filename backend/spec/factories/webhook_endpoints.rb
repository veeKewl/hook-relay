FactoryBot.define do
  factory :webhook_endpoint do
    application
    sequence(:name) { |n| "Webhook Endpoint #{n}" }
    destination_url { "https://example.com/hooks/test" }
    description { "A sample endpoint" }
    status { "active" }

    trait :disabled do
      status { "disabled" }
    end

    trait :archived do
      status { "archived" }
    end
  end
end
