module Deliveries
  module AttemptFinalizer
    def self.complete(attempt, result, blocked: nil)
      attempt.delivery.with_lock do
        delivery = attempt.delivery
        attempt.reload
        now = Delivery.database_time
        if delivery.current_attempt_id != attempt.id || delivery.status != "processing"
          record_late_closure!(delivery, attempt, now)
          next
        end
        if now >= delivery.processing_expires_at
          Recovery.expire!(delivery, attempt, now)
          record_late_closure!(delivery, attempt, now)
          next
        end

        replay = delivery.current_replay_item
        decision = if result.outcome == "failed" && !replay && !blocked
          RetryDecision.call(result:, policy: delivery.policy_snapshot,
            attempts: delivery.automatic_attempts_count, observed_at: result.observed_at || now)
        end

        attempt.update!(outcome: result.outcome, error_category: blocked || result.error_category,
          request_started_at: result.request_started_at, http_status: result.http_status,
          duration_ms: result.duration_ms, observed_at: result.observed_at, completed_at: now,
          transport_closed_at: now, scheduled_retry_at: decision&.due_at)

        if result.outcome == "delivered"
          replay&.update!(execution_status: "delivered")
          delivery.update!(terminal_attributes.merge(status: "delivered", updated_at: now))
        elsif decision&.due_at
          schedule!(delivery, decision.due_at)
        else
          reason = blocked || decision&.reason
          if reason.nil? || reason == "permanent_failure"
            reason = Diagnostics.reason(result.error_category)&.fetch(:code) || "permanent_failure"
          end
          fail_delivery!(delivery, now, reason)
        end
        Dispatcher.log(delivery, outcome: result.outcome, error_category: attempt.error_category,
          origin: attempt.origin)
      end
    end

    def self.fail_attempt!(delivery, attempt, now, reason)
      attempt.update!(outcome: "failed", error_category: reason, completed_at: now)
      fail_delivery!(delivery, now, reason)
      Dispatcher.log(delivery, outcome: "failed", error_category: reason, origin: attempt.origin)
    end

    def self.fail_delivery!(delivery, now, reason, replay_status: "failed", unresolved: nil)
      replay = delivery.current_replay_item
      replay&.update!(execution_status: replay_status, execution_failure_reason: reason)
      delivery.update!(terminal_attributes.merge(status: "failed", last_failure_reason: reason,
        last_terminal_failed_at: now, first_terminal_failure_at: delivery.first_terminal_failure_at || now,
        failure_generation: delivery.failure_generation + 1, unresolved_send_attempt_id: unresolved, updated_at: now))
    end

    def self.schedule!(delivery, due_at, kind: "automatic_retry")
      delivery.update!(status: "scheduled", work_kind: kind,
        work_due_at: due_at, work_generation: delivery.work_generation + 1,
        current_attempt_id: nil, processing_expires_at: nil, recovery_eligible_at: nil, last_enqueued_at: nil,
        interruption_recovery_used: delivery.interruption_recovery_used || kind == "interruption_recovery")
    end

    def self.record_closure(attempt, request_started_at: nil)
      attempt.delivery.with_lock do
        delivery = attempt.delivery
        attempt.reload
        now = Delivery.database_time
        if attempt.completed_at
          record_late_closure!(delivery, attempt, now)
        elsif attempt.send_authorized_at && delivery.current_attempt_id == attempt.id && delivery.status == "processing"
          attempt.update!(transport_closed_at: attempt.transport_closed_at || now,
            request_started_at: request_started_at)
        end
      end
    end

    def self.record_late_closure!(delivery, attempt, now)
      return unless attempt.send_authorized_at && delivery.unresolved_send_attempt_id == attempt.id

      attempt.update!(transport_closed_at: attempt.transport_closed_at || now)
      delivery.update!(unresolved_send_attempt_id: nil)
    end

    def self.terminal_attributes
      { work_kind: nil, work_due_at: nil, processing_expires_at: nil, recovery_eligible_at: nil,
        current_replay_item_id: nil, last_enqueued_at: nil }
    end
  end
end
