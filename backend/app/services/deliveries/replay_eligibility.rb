module Deliveries
  module ReplayEligibility
    def self.reason(delivery, application: delivery.application, endpoint: delivery.webhook_endpoint)
      return "unresolved_send" if delivery.unresolved_send_attempt_id
      return "work_in_progress" if delivery.status.in?(%w[pending scheduled processing])
      return "not_failed" unless delivery.status == "failed"
      return "payload_expired" if payload_expired?(delivery.event)
      return "endpoint_inactive" if application.archived? || endpoint.nil? || endpoint.status != "active"

      nil
    end

    def self.payload_expired?(event)
      event.payload_expired_at? || (Retention::Cleanup.enabled? &&
        event.created_at <= Delivery.database_time - Retention::Cleanup.payload_days.days)
    end
    private_class_method :payload_expired?
  end
end
