module Deliveries
  module HistoryQuery
    def self.summary(delivery)
      endpoint = delivery.webhook_endpoint
      reason = ReplayEligibility.reason(delivery)
      {
        id: delivery.id, application_id: delivery.application_id, event_id: delivery.event_id,
        event_type: delivery.event.event_type, webhook_endpoint_id: delivery.webhook_endpoint_id,
        endpoint_name: endpoint&.name, destination_origin: DestinationSafety.origin(delivery.destination_url),
        status: delivery.status, attempts_count: delivery.attempts_count, created_at: delivery.created_at.iso8601,
        updated_at: delivery.updated_at.iso8601, last_terminal_failed_at: delivery.last_terminal_failed_at&.iso8601,
        next_retry_at: delivery.status == "scheduled" ? delivery.work_due_at&.iso8601(6) : nil,
        last_failure_reason: Diagnostics.reason(delivery.last_failure_reason),
        replay_eligibility: { eligible: reason.nil?, reason: Diagnostics.reason(reason) }
      }
    end

    def self.attempt(attempt)
      error = Diagnostics.reason(attempt.error_category)
      {
        id: attempt.id, attempt_number: attempt.attempt_number, origin: attempt.effective_origin,
        interruption_recovery: attempt.recovery?, replay_item_id: attempt.replay_item_id,
        destination_origin: DestinationSafety.origin(attempt.destination_url),
        status: attempt.error_category == "interrupted" ? "interrupted" : (attempt.outcome || "processing"),
        started_at: attempt.started_at.iso8601, completed_at: attempt.completed_at&.iso8601,
        request_started_at: attempt.request_started_at&.iso8601, http_status: attempt.http_status,
        duration_ms: attempt.duration_ms, error_category: error&.fetch(:code), error_detail: error&.fetch(:message),
        scheduled_retry_at: attempt.scheduled_retry_at&.iso8601(6)
      }
    end

    def self.receipt(item, execution: true)
      data = {
        id: item.id, delivery_id: item.delivery_id, admission_status: item.admission_status,
        result_at: item.result_at&.iso8601, refusal_reason: Diagnostics.reason(item.refusal_reason)
      }
      if item.accepted_at
        data.merge!(accepted_at: item.accepted_at.iso8601, initiator_workspace_id: item.workspace_id)
      end
      if execution
        data.merge!(execution_status: item.execution_status,
          execution_failure_reason: Diagnostics.reason(item.execution_failure_reason))
      end
      data
    end
  end
end
