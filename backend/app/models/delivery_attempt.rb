# One concrete try at sending a Delivery (spec FR-024, FR-033–FR-035).
class DeliveryAttempt < ApplicationRecord
  ERROR_CATEGORIES = %w[
    http_error invalid_response redirect_not_followed timeout connection_failed
    dns_failure tls_error unsafe_destination secret_needs_rotation interrupted
  ].freeze

  self.filter_attributes += [ :destination_url, :response_excerpt ]

  belongs_to :delivery
  belongs_to :replay_item, class_name: "DeliveryReplayItem", optional: true

  def effective_origin
    origin || (attempt_number == 1 ? "initial" : "automatic_retry")
  end

  def recovery?
    interruption_recovery? || (origin.nil? && attempt_number > 1)
  end
end
