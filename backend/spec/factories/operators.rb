FactoryBot.define do
  factory :operator do
    sequence(:normalized_email) { |n| "operator-#{n}@example.test" }
    password { "private-test-password" }
  end
end
