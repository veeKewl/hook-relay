FactoryBot.define do
  factory :application_api_key do
    application
    sequence(:label) { |n| "API Key #{n}" }

    # ApplicationApiKey.generate_for is the only thing that can produce a
    # usable plaintext token (the model never otherwise exposes one), so
    # this factory builds through it rather than FactoryBot's normal
    # attribute assignment, and exposes the plaintext token for specs (US1,
    # US4, US8 all need a real, usable key of their own).
    initialize_with { ApplicationApiKey.generate_for(application, label: label) }

    to_create { |instance| instance } # already persisted by generate_for
  end
end
