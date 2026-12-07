module Api
  module V1
    class DeliveriesController < BaseController
      include AuthenticatesWorkspace
      include CursorPaginatable

      def index
        scope = Current.workspace.deliveries
        scope = scope.where(application_id: params[:application_id]) if params[:application_id].present?
        scope = scope.where(event_id: params[:event_id]) if params[:event_id].present?
        scope = scope.where(webhook_endpoint_id: params[:webhook_endpoint_id]) if params[:webhook_endpoint_id].present?
        scope = scope.where(status: params[:status]) if params[:status].present?
        scope = scope.order("deliveries.created_at DESC, deliveries.id DESC")

        page = paginate_cursor(scope, cursor: params[:cursor], limit: params[:limit], direction: :desc)

        render json: {
          data: page[:records].map { |delivery| serialize(delivery, include_excerpt: false) },
          meta: { next_cursor: page[:next_cursor], limit: page[:limit] }
        }
      end

      def show
        delivery = find_delivery!
        render json: { data: serialize(delivery, include_excerpt: true) }
      end

      private

      def find_delivery!
        Current.workspace.deliveries.find(params[:id])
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
          error_category: attempt.error_category,
          started_at: attempt.started_at.iso8601,
          completed_at: attempt.completed_at&.iso8601
        }
        data[:response_excerpt] = attempt.response_excerpt if include_excerpt
        data
      end
    end
  end
end
