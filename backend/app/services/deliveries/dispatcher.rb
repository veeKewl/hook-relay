module Deliveries
  class Dispatcher
    def initialize(delivery_id)
      @delivery_id = delivery_id
    end

    def call
      attempt_id = Delivery.claim(@delivery_id)
      return unless attempt_id

      delivery, endpoint_secret, event = Delivery.with_connection(prevent_permanent_checkout: true) do
        row = Delivery.find(@delivery_id)
        [ row, row.webhook_endpoint.usable_signing_secret, row.event ]
      end
      secret = endpoint_secret
      unless secret
        complete(delivery, attempt_id, outcome: "failed", error_category: "secret_needs_rotation")
        return
      end

      body, headers = Signer.prepare(event: event, delivery_id: delivery.id,
        attempt_number: delivery.attempts_count, secret: secret, timestamp: Time.current.to_i)

      return unless Delivery.authorize_send(delivery.id, attempt_id)
      return unless Delivery.send_allowed?(delivery.id, attempt_id)

      result, confirmed_closed = perform_transport(delivery, attempt_id, headers, body)

      attributes = result.to_h.except(:retry_after_seconds, :transient)
      begin
        complete(delivery, attempt_id, **attributes, transport_closed_at: Time.current,
          confirmed_closed: confirmed_closed)
      rescue ActiveRecord::ActiveRecordError
        # The transport has returned and closed. Preserve what we know so a
        # database interruption cannot turn a known HTTP result into a retry.
        complete(delivery, attempt_id, **attributes, transport_closed_at: Time.current,
          confirmed_closed: confirmed_closed)
      end
    end

    def self.log(delivery, outcome:, error_category:, origin: nil)
      Rails.logger.info({
        component: "Deliveries::Dispatcher",
        workspace_id: delivery.application.workspace_id,
        application_id: delivery.application_id,
        webhook_endpoint_id: delivery.webhook_endpoint_id,
        event_id: delivery.event_id,
        delivery_id: delivery.id,
        attempt_number: delivery.attempts_count,
        outcome: outcome,
        origin: origin,
        error_category: Diagnostics.reason(error_category)&.fetch(:code)
      }.to_json)
    end

    private

    def perform_transport(delivery, attempt_id, headers, body)
      transport_closed = false
      request_started_at = nil
      result = SafeRequestClient.call(url: delivery.destination_url, headers: headers, body: body,
        before_send: -> { Delivery.send_allowed?(delivery.id, attempt_id) },
        on_close: lambda { |started_at|
          request_started_at = started_at
          transport_closed = true
        })
      [ result, transport_closed ]
    rescue StandardError
      if transport_closed
        Delivery.record_transport_closure(delivery.id, attempt_id, request_started_at: request_started_at)
      end
      raise
    end

    def complete(delivery, attempt_id, outcome:, error_category: nil, confirmed_closed: false, **attributes)
      persisted = Delivery.complete_attempt(delivery_id: delivery.id, attempt_id: attempt_id,
        outcome: outcome, error_category: error_category, **attributes)
      if persisted
        self.class.log(delivery, outcome: outcome, error_category: error_category)
      elsif confirmed_closed
        Delivery.record_transport_closure(delivery.id, attempt_id)
      end
    end
  end
end
