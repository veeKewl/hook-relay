require "openssl"

module Deliveries
  # HMAC-SHA256 canonical signing (spec FR-026–FR-027;
  # contracts/webhook-delivery-contract.md). The canonical signed string is
  # "<timestamp>.<raw body bytes>" — the same shape Stripe/GitHub use,
  # chosen specifically so it is already a familiar, reviewed pattern.
  module Signer
    VERSION = "v1"

    def self.sign(secret:, timestamp:, raw_body:)
      canonical = "#{timestamp}.#{raw_body}"
      OpenSSL::HMAC.hexdigest("SHA256", secret, canonical)
    end
  end
end
