require "openssl"

module Deliveries
  # HMAC-SHA256 canonical signing (spec FR-026–FR-027;
  # contracts/webhook-delivery-contract.md). The canonical signed string is
  # "<timestamp>.<raw body bytes>" — the same shape Stripe/GitHub use,
  # chosen specifically so it is already a familiar, reviewed pattern.
  module Signer
    VERSION = "v1"

    def self.prepare(event:, delivery_id:, attempt_number:, secret:, timestamp:)
      body = { event_id: event.id, type: event.event_type, data: event.payload }.to_json
      headers = {
        "Content-Type" => "application/json",
        "X-HookRelay-Event-Id" => event.id,
        "X-HookRelay-Delivery-Id" => delivery_id,
        "X-HookRelay-Attempt" => attempt_number.to_s,
        "X-HookRelay-Event-Type" => event.event_type,
        "X-HookRelay-Timestamp" => timestamp.to_s,
        "X-HookRelay-Signature-Version" => VERSION,
        "X-HookRelay-Signature" => sign(secret: secret, timestamp: timestamp, raw_body: body)
      }
      [ body, headers ]
    end

    def self.sign(secret:, timestamp:, raw_body:)
      canonical = "#{timestamp}.#{raw_body}"
      OpenSSL::HMAC.hexdigest("SHA256", secret, canonical)
    end
  end
end
