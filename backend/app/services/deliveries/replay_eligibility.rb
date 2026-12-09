module Deliveries
  module ReplayEligibility
    def self.reason(delivery, application: delivery.application, endpoint: delivery.webhook_endpoint)
      return "unresolved_send" if delivery.unresolved_send_attempt_id
      return "work_in_progress" if delivery.status.in?(%w[pending scheduled processing])
      return "not_failed" unless delivery.status == "failed"
      return "endpoint_inactive" if application.archived? || endpoint.nil? || endpoint.status != "active"

      nil
    end
  end
end
