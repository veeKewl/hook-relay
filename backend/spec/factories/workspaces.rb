FactoryBot.define do
  factory :workspace do
    sequence(:name) { |n| "Workspace #{n}" }
    sequence(:api_token) { |n| "wst_#{n}#{SecureRandom.hex(8)}" }
  end
end
