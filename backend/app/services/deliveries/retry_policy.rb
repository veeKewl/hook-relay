module Deliveries
  module RetryPolicy
    COLUMNS = {
      "enabled" => :retries_enabled,
      "max_attempts" => :max_attempts,
      "initial_delay_seconds" => :initial_delay_seconds,
      "max_delay_seconds" => :max_delay_seconds
    }.freeze

    def self.read(record)
      COLUMNS.transform_values { |column| record.public_send(column) }
    end

    def self.replace!(record, policy)
      if policy.nil? && record.is_a?(WebhookEndpoint)
        record.update!(COLUMNS.values.index_with(nil))
        return
      end

      validate!(policy)
      record.update!(COLUMNS.to_h { |name, column| [ column, policy.fetch(name) ] })
    end

    def self.validate!(policy)
      unless policy.is_a?(Hash) && policy.keys.sort == COLUMNS.keys.sort
        raise ArgumentError, "Supply all four retry policy fields"
      end
      raise ArgumentError, "enabled must be a boolean" unless [ true, false ].include?(policy["enabled"])

      attempts, initial, maximum = policy.values_at("max_attempts", "initial_delay_seconds", "max_delay_seconds")
      return if [ attempts, initial, maximum ].all?(Integer) &&
        attempts.between?(1, 10) && initial.between?(1, maximum) && maximum <= 86_400

      raise ArgumentError, "Use 1–10 attempts and whole seconds with 1 ≤ initial delay ≤ maximum delay ≤ 86,400"
    end
  end
end
