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

      timestamp = Time.current.to_i
      body = { event_id: event.id, type: event.event_type, data: event.payload }.to_json
      headers = {
        "Content-Type" => "application/json",
        "X-HookRelay-Event-Id" => event.id,
        "X-HookRelay-Delivery-Id" => delivery.id,
        "X-HookRelay-Attempt" => delivery.attempts_count.to_s,
        "X-HookRelay-Event-Type" => event.event_type,
        "X-HookRelay-Timestamp" => timestamp.to_s,
        "X-HookRelay-Signature-Version" => Signer::VERSION,
        "X-HookRelay-Signature" => Signer.sign(secret: secret, timestamp: timestamp, raw_body: body)
      }

      return unless Delivery.authorize_send(delivery.id, attempt_id)
      return unless Delivery.send_allowed?(delivery.id, attempt_id)

      result = perform_transport(delivery, attempt_id, headers, body)

      attributes = result.to_h
      begin
        complete(delivery, attempt_id, **attributes, transport_closed_at: Time.current)
      rescue ActiveRecord::ActiveRecordError
        # The transport has returned and closed. Preserve what we know so a
        # database interruption cannot turn a known HTTP result into a retry.
        complete(delivery, attempt_id, **attributes, transport_closed_at: Time.current)
      end
    end

    def self.log(delivery, outcome:, error_category:)
      Rails.logger.info({
        component: "Deliveries::Dispatcher",
        application_id: delivery.application_id,
        webhook_endpoint_id: delivery.webhook_endpoint_id,
        event_id: delivery.event_id,
        delivery_id: delivery.id,
        attempt_number: delivery.attempts_count,
        outcome: outcome,
        error_category: error_category
      }.to_json)
    end

    private

    def perform_transport(delivery, attempt_id, headers, body)
      transport_closed = false
      request_started_at = nil
      SafeRequestClient.call(url: delivery.destination_url, headers: headers, body: body,
        before_send: -> { Delivery.send_allowed?(delivery.id, attempt_id) },
        on_close: lambda { |started_at|
          request_started_at = started_at
          transport_closed = true
        })
    rescue StandardError
      if transport_closed
        Delivery.record_transport_closure(delivery.id, attempt_id, request_started_at: request_started_at)
      end
      raise
    end

    def complete(delivery, attempt_id, outcome:, error_category: nil, **attributes)
      persisted = Delivery.complete_attempt(delivery_id: delivery.id, attempt_id: attempt_id,
        outcome: outcome, error_category: error_category, **attributes)
      self.class.log(delivery, outcome: outcome, error_category: error_category) if persisted
    end
  end
end
