FactoryBot.define do
  factory :delivery_replay_item do
    delivery
    application { delivery.application }
    workspace { application.workspace }
    confirmation_id { SecureRandom.uuid }
    confirmation_digest { "test-confirmation-digest" }
    expected_failure_generation { delivery.failure_generation }
    expected_endpoint_revision { delivery.webhook_endpoint.destination_revision }
    destination_change_acknowledged { false }
  end
end
