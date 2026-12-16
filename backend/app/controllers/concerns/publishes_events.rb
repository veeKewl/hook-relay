module PublishesEvents
  extend ActiveSupport::Concern

  private

  def publish_event(application)
    input = Events::PublishInput.call(env: request.env, key: request.headers["Idempotency-Key"])
    result = Events::Publisher.call(application: application, **input)
    ActiveSupport::Notifications.instrument("accepted.hookrelay",
      request_id: request.request_id, workspace_id: application.workspace_id, application_id: application.id,
      event_id: result.event.id, outcome: result.replay ? "reused" : "accepted")
    payload = result.event.payload_expired_at? ? input.fetch(:payload) : result.event.payload
    render json: { data: event_json(result, payload) }, status: :accepted
  rescue Events::PublishInput::Error => error
    render_error(error.code, error.message, status: error.status)
  rescue Events::Publisher::ArchivedApplicationError
    render_error(:application_archived, "This application is archived and cannot publish events", status: :forbidden)
  rescue Events::Publisher::ConflictError
    render_error(:idempotency_key_conflict,
      "This idempotency key was already used with a different event type or payload", status: :conflict)
  rescue AdmissionUsage::Denied => error
    response.set_header("Retry-After", error.retry_after.to_s) if error.retry_after
    render_error(:quota_exceeded, error.message, status: :too_many_requests)
  rescue ActiveRecord::ConnectionNotEstablished, ActiveRecord::ConnectionTimeoutError,
      ActiveRecord::LockWaitTimeout, Events::PublishFingerprint::Unavailable
    response.set_header("Retry-After", "5")
    render_error(:admission_unavailable, "Event acceptance is temporarily unavailable. Retry with the same key.",
      status: :service_unavailable)
  rescue ActiveRecord::RecordInvalid => error
    render_validation_errors(error.record)
  end

  def event_json(result, payload)
    event = result.event
    {
      id: event.id,
      application_id: event.application_id,
      event_type: event.event_type,
      payload: payload,
      idempotency_key: result.idempotency_key,
      created_at: event.created_at.iso8601,
      deliveries: event.deliveries.map { |delivery| DeliveryHistory.event_summary(delivery) }
    }
  end
end
