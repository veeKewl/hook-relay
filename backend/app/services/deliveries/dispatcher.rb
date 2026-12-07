module Deliveries
  # Orchestrates one DeliveryJob run: claim -> (secret check) -> sign ->
  # SafeRequestClient -> record outcome -> structured log (spec FR-022,
  # FR-026, FR-030, FR-056; research.md §2, §7).
  class Dispatcher
    def initialize(delivery_id)
      @delivery_id = delivery_id
    end

    def call
      attempt_id = Delivery.claim(@delivery_id)
      return if attempt_id.nil?

      delivery = Delivery.find(@delivery_id)
      endpoint = delivery.webhook_endpoint

      if endpoint.needs_secret_rotation?
        complete(delivery, attempt_id, outcome: "failed", error_category: "secret_needs_rotation")
        return
      end

      event = delivery.event
      timestamp = Time.current.to_i
      body = { type: event.event_type, data: event.payload }.to_json
      signature = Signer.sign(secret: endpoint.usable_signing_secret, timestamp: timestamp, raw_body: body)

      headers = {
        "Content-Type" => "application/json",
        "X-HookRelay-Event-Id" => event.id,
        "X-HookRelay-Delivery-Id" => delivery.id,
        "X-HookRelay-Attempt" => delivery.attempts_count.to_s,
        "X-HookRelay-Event-Type" => event.event_type,
        "X-HookRelay-Timestamp" => timestamp.to_s,
        "X-HookRelay-Signature-Version" => Signer::VERSION,
        "X-HookRelay-Signature" => signature
      }

      result = SafeRequestClient.call(url: delivery.destination_url, headers: headers, body: body)

      complete(
        delivery, attempt_id,
        outcome: result.outcome, http_status: result.http_status, duration_ms: result.duration_ms,
        error_category: result.error_category, response_excerpt: result.response_excerpt
      )
    end

    private

    def complete(delivery, attempt_id, outcome:, http_status: nil, duration_ms: nil, error_category: nil, response_excerpt: nil)
      Delivery.complete_attempt(
        delivery_id: delivery.id, attempt_id: attempt_id, outcome: outcome,
        http_status: http_status, duration_ms: duration_ms,
        error_category: error_category, response_excerpt: response_excerpt
      )
      log(delivery, outcome: outcome, error_category: error_category)
    end

    # Structured, machine-parseable context (spec FR-056, Constitution
    # Principle VIII) — an explicit field allow-list, never a raw model
    # `inspect`, so a secret field can never leak into this log line.
    def log(delivery, outcome:, error_category:)
      Rails.logger.info(
        {
          component: "Deliveries::Dispatcher",
          application_id: delivery.application_id,
          webhook_endpoint_id: delivery.webhook_endpoint_id,
          event_id: delivery.event_id,
          delivery_id: delivery.id,
          attempt_number: delivery.attempts_count,
          outcome: outcome,
          error_category: error_category
        }.to_json
      )
    end
  end
end
