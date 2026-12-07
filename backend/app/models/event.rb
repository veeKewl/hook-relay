# A single occurrence an application published to HookRelay (spec FR-001,
# FR-011). Immutable once created: no updated_at, no in-place edits.
class Event < ApplicationRecord
  self.filter_attributes += [ :payload, :idempotency_key ]

  attribute :payload, ExactEventPayload.new

  belongs_to :application
  has_many :deliveries, dependent: :restrict_with_exception

  validates :event_type, presence: true
  validate :event_type_must_be_supported
  validate :payload_must_be_a_json_object

  private

  def event_type_must_be_supported
    return if event_type.blank? # presence validation already reports this

    unless EventType.supported_by?(application, event_type)
      errors.add(:event_type, "is not a supported event type for this application")
    end
  end

  def payload_must_be_a_json_object
    errors.add(:payload, "must be a JSON object") unless payload.is_a?(Hash)
  end
end
