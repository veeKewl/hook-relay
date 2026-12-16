require "bigdecimal"
require "openssl"

module Events
  module PublishFingerprint
    ALGORITHM_VERSION = 1
    KEY_FORMAT = /\A[0-9a-f]{64}\z/i

    class Unavailable < StandardError; end

    def self.current_key_version
      version = Integer(ENV.fetch("HOOKRELAY_PUBLISH_DIGEST_KEY_VERSION", "1"), 10)
      raise Unavailable, "Invalid publish digest key version" unless version.positive?

      version
    rescue ArgumentError
      raise Unavailable, "Invalid publish digest key version"
    end

    def self.call(event_type, payload, key_version:, algorithm_version:)
      raise Unavailable, "Unknown publish digest algorithm" unless algorithm_version == ALGORITHM_VERSION

      data = JSON.generate([ event_type, canonical(payload) ], max_nesting: false)
      OpenSSL::HMAC.hexdigest("SHA256", key_for(key_version), data)
    end

    def self.key_for(version)
      if version == current_key_version
        key = ENV["HOOKRELAY_PUBLISH_DIGEST_KEY"]
        return "hookrelay-local-test-fingerprint-key" if key.blank? && !Rails.env.production?
      else
        key = JSON.parse(ENV.fetch("HOOKRELAY_PREVIOUS_PUBLISH_DIGEST_KEYS", "{}")).fetch(version.to_s, nil)
      end
      raise Unavailable, "Publish digest key unavailable" unless key.is_a?(String) && KEY_FORMAT.match?(key)

      [ key ].pack("H*")
    rescue JSON::ParserError, NoMethodError
      raise Unavailable, "Invalid previous publish digest keys"
    end
    private_class_method :key_for

    # Tag containers and numbers so a user-supplied array or string cannot impersonate a normalized number.
    # BigDecimal.split keeps very large exact decimals compact without introducing floating-point rounding.
    def self.canonical(value)
      case value
      when Hash then [ "object", value.sort_by { |key, _| key }.map { |key, item| [ key, canonical(item) ] } ]
      when Array then [ "array", value.map { |item| canonical(item) } ]
      when Integer, Float, BigDecimal, JSON::Fragment
        decimal = BigDecimal(value.is_a?(JSON::Fragment) ? value.to_json : value.to_s)
        return [ "number", "0" ] if decimal.zero?

        [ "number", *decimal.split ]
      else value
      end
    end
    private_class_method :canonical
  end
end
