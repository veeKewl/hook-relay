module Api
  module V1
    module Applications
      # Dashboard's own "publish test event" action (spec FR-040) —
      # workspace-token authenticated, with the application explicitly
      # chosen by the user rather than derived from a credential. Calls the
      # identical Events::Publisher service as the API-key ingestion path.
      class EventsController < Api::V1::BaseController
        include AuthenticatesWorkspace

        def create
          application = Current.workspace.applications.find(params[:application_id])

          result = Events::Publisher.call(
            application: application,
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
end
