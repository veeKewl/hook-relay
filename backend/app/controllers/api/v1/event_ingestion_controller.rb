module Api
  module V1
    # POST /api/v1/events only — authenticated with an application API key,
    # deliberately NOT `AuthenticatesWorkspace` (spec FR-002). Kept separate
    # from Api::V1::EventsController (workspace-token read access) because
    # AuthenticatesWorkspace's before_action would otherwise have to apply
    # to every action on one shared controller.
    class EventIngestionController < BaseController
      include AuthenticatesApplicationApiKey

      MAX_PAYLOAD_BYTES = 256 * 1024

      before_action :enforce_payload_size_limit

      def create
        result = Events::Publisher.call(
          application: Current.application,
          event_type: params[:type],
          payload: normalized_data,
          idempotency_key: request.headers["Idempotency-Key"].presence
        )

        render json: { data: serialize(result.event) }, status: :accepted
      rescue Events::Publisher::ArchivedApplicationError
        render_error(:application_archived, "This application is archived and cannot publish events", status: :forbidden)
      rescue Events::Publisher::ConflictError
        render_error(:idempotency_key_conflict,
                     "This idempotency key was already used with a different event type or payload",
                     status: :conflict)
      rescue ActiveRecord::RecordInvalid => e
        render_validation_errors(e.record)
      end

      private

      # Checked via the Content-Length header alone — before `params` is
      # ever touched, so no JSON parsing has happened yet (Rails parses the
      # body lazily, on first access to `params`). A request with no
      # Content-Length (chunked) falls back to a bounded raw-body read.
      def enforce_payload_size_limit
        declared_length = request.content_length

        if declared_length
          return unless declared_length > MAX_PAYLOAD_BYTES
        else
          body = request.body.read(MAX_PAYLOAD_BYTES + 1)
          return if body.nil? || body.bytesize <= MAX_PAYLOAD_BYTES

          request.body.rewind if request.body.respond_to?(:rewind)
        end

        render_error(:payload_too_large, "Request body exceeds the 256KB limit", status: 413)
      end

      def normalized_data
        raw = params[:data]
        return {} if raw.blank?

        JSON.parse(raw.to_json)
      rescue JSON::ParserError
        {}
      end

      def serialize(event)
        {
          id: event.id,
          application_id: event.application_id,
          event_type: event.event_type,
          payload: event.payload,
          idempotency_key: event.idempotency_key,
          created_at: event.created_at.iso8601,
          deliveries: event.deliveries.map { |d| { id: d.id, webhook_endpoint_id: d.webhook_endpoint_id, status: d.status } }
        }
      end
    end
  end
end
