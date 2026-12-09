module DeliveryHistory
  LEGACY_CATEGORY = {
    "transient_dns" => "dns_failure",
    "endpoint_inactive" => "interrupted",
    "destination_changed" => "interrupted",
    "not_sent" => "interrupted"
  }.freeze

  def self.legacy_enabled?
    ENV["LEGACY_DELIVERY_HISTORY"] == "true"
  end

  def self.status(delivery)
    return "failed" if delivery.first_terminal_failure_at
    return "processing" if delivery.status == "scheduled"

    delivery.status
  end

  def self.updated_at(delivery)
    delivery.first_terminal_failure_at || delivery.updated_at
  end

  def self.filter_status(scope, value)
    case value
    when "failed"
      scope.where(status: "failed").or(scope.where.not(first_terminal_failure_at: nil))
    when "processing"
      scope.where(first_terminal_failure_at: nil, status: %w[processing scheduled])
    when "pending", "delivered"
      scope.where(first_terminal_failure_at: nil, status: value)
    else
      scope.none
    end
  end

  def self.error_category(attempt, legacy: false)
    category = attempt.error_category
    return "connection_failed" if legacy && category == "invalid_response"

    LEGACY_CATEGORY.fetch(category, category)
  end

  def self.event_summary(delivery, effective: false)
    summary = { id: delivery.id, webhook_endpoint_id: delivery.webhook_endpoint_id, status: status(delivery) }
    return summary unless effective

    summary.merge(effective_status: delivery.status,
      next_retry_at: delivery.status == "scheduled" ? delivery.work_due_at&.iso8601 : nil,
      last_failure_reason: Deliveries::Diagnostics.reason(delivery.last_failure_reason)&.fetch(:code))
  end
end
