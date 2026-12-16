module Events
  class PublishInput
    class Error < StandardError
      attr_reader :code, :status

      def initialize(code, message, status)
        super(message)
        @code = code
        @status = status
      end
    end

    def self.call(env:, key:)
      if env[EventPublishBody::TIMEOUT_KEY]
        raise Error.new(:request_timeout, "Event body did not arrive before the request deadline", 408)
      end

      if env[EventPublishBody::OVERFLOW_KEY]
        raise Error.new(:payload_too_large, "Request body exceeds the 256KB limit", 413)
      end

      raw = env.fetch(EventPublishBody::BODY_KEY, "").dup.force_encoding(Encoding::UTF_8)
      raise EncodingError unless raw.valid_encoding?

      body = JSON.parse(raw, decimal_class: JSON::Fragment)
      unless body.is_a?(Hash) && body["type"].is_a?(String) && body["type"].present? &&
          body["data"].is_a?(Hash) && storable?(body)
        raise Error.new(:validation_failed, "A string type and a JSON object for data are required", 422)
      end

      if key && (key.bytesize > 255 || !key.dup.force_encoding(Encoding::UTF_8).valid_encoding? ||
          key.b.strip.empty? || key.b.match?(/[\x00-\x1f\x7f]/n))
        raise Error.new(:validation_failed, "Idempotency-Key must be 1–255 bytes without control characters", 422)
      end

      { event_type: body["type"], payload: body["data"], idempotency_key: key }
    rescue JSON::ParserError, EncodingError
      raise Error.new(:invalid_json, "Request body must contain valid JSON", 400)
    end

    def self.storable?(value)
      case value
      when Hash then value.all? { |key, item| storable?(key) && storable?(item) }
      when Array then value.all? { |item| storable?(item) }
      when String then value.valid_encoding? && !value.include?("\0")
      when Float then value.finite?
      else true
      end
    end
    private_class_method :storable?
  end
end
