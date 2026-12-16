if Rails.env.production?
  ActiveSupport::Notifications.subscribe("accepted.hookrelay") do |event|
    Rails.logger.info({ event: "event_acceptance", **event.payload }.to_json)
  end

  ActiveSupport::Notifications.subscribe("process_action.action_controller") do |event|
    payload = event.payload
    Rails.logger.info({
      event: "api_request",
      request_id: payload.fetch(:request).request_id,
      method: payload[:method],
      controller: payload[:controller],
      action: payload[:action],
      status: payload[:status] || 500,
      duration_ms: event.duration.round
    }.to_json)
  end
end
