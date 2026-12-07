class EventSubscription < ApplicationRecord
  belongs_to :webhook_endpoint

  validates :event_type, inclusion: { in: EventType::CATALOG }
  validates :event_type, uniqueness: { scope: :webhook_endpoint_id }
  validate :event_type_must_be_supported_by_application

  private

  def event_type_must_be_supported_by_application
    return if event_type.blank? || webhook_endpoint.blank?

    return if EventType.supported_by?(webhook_endpoint.application, event_type)

    errors.add(:event_type, "is not supported by this application: #{event_type}")
  end
end
