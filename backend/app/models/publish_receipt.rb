class PublishReceipt < ApplicationRecord
  WINDOW = 90.days

  self.filter_attributes += [ :idempotency_key, :canonical_digest ]

  belongs_to :application
  belongs_to :event

  def self.record!(event, payload: event.payload, idempotency_key: event.idempotency_key)
    key_version = Events::PublishFingerprint.current_key_version
    algorithm_version = Events::PublishFingerprint::ALGORITHM_VERSION

    create!(
      application_id: event.application_id, event: event, idempotency_key: idempotency_key,
      accepted_at: event.created_at, expires_at: event.created_at + WINDOW,
      canonical_digest: Events::PublishFingerprint.call(event.event_type, payload, key_version:, algorithm_version:),
      key_version: key_version, algorithm_version: algorithm_version
    )
  end

  def equivalent?(event_type, payload)
    digest = Events::PublishFingerprint.call(event_type, payload, key_version:, algorithm_version:)
    ActiveSupport::SecurityUtils.secure_compare(canonical_digest, digest)
  end
end
