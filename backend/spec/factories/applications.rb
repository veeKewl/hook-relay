FactoryBot.define do
  factory :application do
    workspace
    sequence(:name) { |n| "Application #{n}" }
    description { "A sample application" }
    environment { "development" }
    status { "active" }

    trait :archived do
      status { "archived" }
      archived_at { Time.current }
    end
  end
end
