# frozen_string_literal: true

require "time"

class ResponseScenario
  MAX_CAPTURES = 100

  def initialize
    reset
  end

  def configure(responses)
    unless responses.is_a?(Array) && responses.size.between?(1, 10) && responses.all? { |item| self.class.valid?(item) }
      raise ArgumentError, "Supply 1–10 valid response entries"
    end

    @responses = responses
    @position = 0
  end

  def reset
    configure([{ "status" => 200 }])
    @captures = []
  end

  def record(headers:, verified:)
    response = verified ? next_response : { "status" => 401 }
    @captures << {
      event_id: headers["x-hookrelay-event-id"],
      delivery_id: headers["x-hookrelay-delivery-id"],
      attempt_number: headers["x-hookrelay-attempt"]&.to_i,
      received_at: Time.now.utc.iso8601(6),
      signature_valid: verified,
      response_status: response.fetch("status")
    }
    @captures.shift if @captures.size > MAX_CAPTURES
    response
  end

  def captures
    @captures.dup
  end

  def self.valid?(entry)
    return false unless entry.is_a?(Hash) && (entry.keys - %w[status delay_seconds retry_after]).empty?

    status = entry["status"]
    delay = entry.fetch("delay_seconds", 0)
    retry_after = entry["retry_after"]
    status.is_a?(Integer) && status.between?(200, 599) &&
      delay.is_a?(Integer) && delay.between?(0, 15) &&
      (retry_after.nil? || (retry_after.is_a?(String) && retry_after.bytesize <= 128 && !retry_after.match?(/[[:cntrl:]]/)))
  end

  private

  def next_response
    response = @responses.fetch(@position)
    @position += 1 if @position < @responses.size - 1
    response
  end
end
