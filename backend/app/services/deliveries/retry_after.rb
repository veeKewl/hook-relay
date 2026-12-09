require "time"

module Deliveries
  module RetryAfter
    MAX_SECONDS = 86_400

    def self.seconds(values, observed_at)
      return unless values&.size == 1

      value = values.first.strip
      if value.match?(/\A[0-9]+\z/)
        digits = value.sub(/\A0+/, "")
        return MAX_SECONDS if digits.length > 5

        return [ digits.to_i, MAX_SECONDS ].min
      end

      delay = Time.httpdate(value) - observed_at
      [ delay.ceil, MAX_SECONDS ].min unless delay.negative?
    rescue ArgumentError
      nil
    end
  end
end
