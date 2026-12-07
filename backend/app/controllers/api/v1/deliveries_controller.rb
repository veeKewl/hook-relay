module Api
  module V1
    class DeliveriesController < BaseController
      include ReadsDeliveryHistory
      before_action :require_legacy_history

      private

      def require_legacy_history
        return if DeliveryHistory.legacy_enabled?

        render_error(:delivery_history_retired, "Use /api/v2/deliveries for delivery history", status: :gone)
      end

      def serialize(delivery, include_excerpt:)
        {
          id: delivery.id,
          event_id: delivery.event_id,
          webhook_endpoint_id: delivery.webhook_endpoint_id,
          application_id: delivery.application_id,
          status: delivery.status,
          destination_url: delivery.destination_url,
          attempts: delivery.attempts.order(:attempt_number).map { |a| serialize_attempt(a, include_excerpt: include_excerpt) },
          created_at: delivery.created_at.iso8601,
          updated_at: delivery.updated_at.iso8601
        }
      end

      def serialize_attempt(attempt, include_excerpt:)
        data = {
          id: attempt.id,
          attempt_number: attempt.attempt_number,
          destination_url: attempt.destination_url,
          outcome: attempt.outcome,
          http_status: attempt.http_status,
          duration_ms: attempt.duration_ms,
          error_category: attempt.error_category == "invalid_response" ? "connection_failed" : attempt.error_category,
          started_at: attempt.started_at.iso8601,
          completed_at: attempt.completed_at&.iso8601
        }
        data[:response_excerpt] = attempt.response_excerpt if include_excerpt
        data
      end
    end
  end
end
