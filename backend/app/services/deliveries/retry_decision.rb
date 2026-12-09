module Deliveries
  module RetryDecision
    Decision = Data.define(:due_at, :reason)

    def self.call(result:, policy:, attempts:, observed_at:, random: Random)
      status = result.http_status
      retryable = status ? [ 408, 429 ].include?(status) || status.between?(500, 599) : result.transient
      return Decision.new(nil, "permanent_failure") unless retryable
      return Decision.new(nil, "retries_disabled") unless policy.fetch("enabled")
      return Decision.new(nil, "attempts_exhausted") unless remaining?(policy, attempts)

      delay = backoff(policy, attempts, random:)
      if [ 429, 503 ].include?(status) && result.retry_after_seconds
        delay = [ delay, result.retry_after_seconds ].max
      end
      Decision.new(observed_at + [ delay, policy.fetch("max_delay_seconds") ].min, nil)
    end

    def self.remaining?(policy, attempts)
      policy.fetch("enabled") && attempts < policy.fetch("max_attempts")
    end

    def self.backoff(policy, attempts, random: Random)
      ceiling = [ policy.fetch("max_delay_seconds"), policy.fetch("initial_delay_seconds") * 2**(attempts - 1) ].min
      random.rand(((ceiling + 1) / 2)..ceiling)
    end
  end
end
