module PublishesEvents
  extend ActiveSupport::Concern

  private

  def publish_event(application)
    input = Events::PublishInput.call(env: request.env, key: request.headers["Idempotency-Key"])
    event = Events::Publisher.call(application: application, **input).event
    render json: { data: event_json(event) }, status: :accepted
  rescue Events::PublishInput::Error => error
    render_error(error.code, error.message, status: error.status)
  rescue Events::Publisher::ArchivedApplicationError
    render_error(:application_archived, "This application is archived and cannot publish events", status: :forbidden)
  rescue Events::Publisher::ConflictError
    render_error(:idempotency_key_conflict,
      "This idempotency key was already used with a different event type or payload", status: :conflict)
  rescue ActiveRecord::RecordInvalid => error
    render_validation_errors(error.record)
  end

  def event_json(event)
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
