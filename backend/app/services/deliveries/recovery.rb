module Deliveries
  module Recovery
    def self.reconcile(delivery)
      delivery.with_lock do
        next unless delivery.status == "processing" && delivery.processing_expires_at

        attempt = delivery.current_open_attempt
        next unless attempt

        now = Delivery.database_time
        if now >= delivery.processing_expires_at
          expire!(delivery, attempt, now)
        elsif delivery.recovery_eligible_at && now >= delivery.recovery_eligible_at
          recover!(delivery, attempt, now)
        end
      end
    end

    def self.expire!(delivery, attempt, now)
      unresolved = attempt.send_authorized_at && !attempt.transport_closed_at
      reason = attempt.recovery? || attempt.send_authorized_at ? "outcome_unknown" : "not_sent"
      attempt.update!(outcome: "failed", error_category: "interrupted", completed_at: now)
      AttemptFinalizer.fail_delivery!(delivery, now, reason, unresolved: unresolved ? attempt.id : nil)
      Dispatcher.log(delivery, outcome: "failed", error_category: reason, origin: attempt.origin)
    end

    def self.recover!(delivery, attempt, now)
      return if attempt.send_authorized_at && !attempt.transport_closed_at

      unless !delivery.interruption_recovery_used && RetryDecision.remaining?(delivery.policy_snapshot,
        delivery.automatic_attempts_count)
        delivery.update!(recovery_eligible_at: nil)
        return
      end

      due_at = now + RetryDecision.backoff(delivery.policy_snapshot, delivery.automatic_attempts_count)
      attempt.update!(outcome: "failed", error_category: "interrupted", completed_at: now, scheduled_retry_at: due_at)
      AttemptFinalizer.schedule!(delivery, due_at, kind: "interruption_recovery")
      Dispatcher.log(delivery, outcome: "failed", error_category: "interrupted", origin: attempt.origin)
    end
  end
end
