module Api
  module V1
    # GET only — workspace-scoped reads across the operator's applications. The write path (POST) lives on
    # Api::V1::EventIngestionController (application-API-key auth) and
    # Api::V1::Applications::EventsController (dashboard test-publish).
    class EventsController < BaseController
      include AuthenticatesWorkspace
      include CursorPaginatable

      def index
        retire_legacy_filter!("/api/v4/events", :application_id)
        return if performed?

        scope = Current.workspace.events
        scope = scope.where(application_id: params[:application_id]) if params[:application_id].present?
        scope = scope.where(event_type: params[:event_type]) if params[:event_type].present?
        scope = scope.order("events.created_at DESC, events.id DESC")

        page = paginate_cursor(scope, cursor: params[:cursor], limit: params[:limit], direction: :desc)

        render json: {
          data: page[:records].map { |event| serialize(event) },
          meta: { next_cursor: page[:next_cursor], limit: page[:limit] }
        }
      end

      def show
        event = find_event!
        render json: { data: serialize(event).merge(payload_json: JSON.pretty_generate(event.payload)) }
      end

      private

      def find_event!
        Current.workspace.events.find(params[:id])
      end

      def serialize(event)
        {
          id: event.id,
          application_id: event.application_id,
          event_type: event.event_type,
          payload: event.payload,
          payload_expired_at: event.payload_expired_at&.iso8601,
          idempotency_key: event.idempotency_key,
          created_at: event.created_at.iso8601,
          deliveries: event.deliveries.map { |delivery| DeliveryHistory.event_summary(delivery, effective: true) }
        }
      end
    end
  end
end
