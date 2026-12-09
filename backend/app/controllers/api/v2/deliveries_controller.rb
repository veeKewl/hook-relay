module Api
  module V2
    class DeliveriesController < Api::V1::BaseController
      include ReadsDeliveryHistory

      private

      def serialize(delivery, include_excerpt:)
        {
          id: delivery.id, event_id: delivery.event_id, webhook_endpoint_id: delivery.webhook_endpoint_id,
          application_id: delivery.application_id, status: DeliveryHistory.status(delivery),
          destination_origin: DestinationSafety.origin(delivery.destination_url),
          attempts: delivery.original_attempts.map { |attempt| serialize_attempt(attempt) },
          created_at: delivery.created_at.iso8601, updated_at: DeliveryHistory.updated_at(delivery).iso8601
        }
      end

      def serialize_attempt(attempt)
        {
          id: attempt.id, attempt_number: attempt.attempt_number,
          destination_origin: DestinationSafety.origin(attempt.destination_url),
          outcome: attempt.outcome, http_status: attempt.http_status, duration_ms: attempt.duration_ms,
          error_category: DeliveryHistory.error_category(attempt), started_at: attempt.started_at.iso8601,
          request_started_at: attempt.request_started_at&.iso8601, completed_at: attempt.completed_at&.iso8601
        }
      end
    end
  end
end
