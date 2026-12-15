module Deliveries
  class ReplayAdmission
    def initialize(workspace)
      @workspace = workspace
    end

    def call(receipt_ids)
      receipt_ids.map { |id| process(id) }
    end

    private

    def process(receipt_id)
      AdmissionUsage.with_publish_lock { process_locked(receipt_id) }
    end

    def process_locked(receipt_id)
      @workspace.with_lock do
        item = DeliveryReplayItem.lock.find_by!(workspace_id: @workspace.id, id: receipt_id)
        next item unless item.admission_status == "unfinished"

        application = @workspace.applications.lock.find(item.application_id)
        endpoint_id = application.deliveries.where(id: item.delivery_id).pick(:webhook_endpoint_id)
        endpoint = application.webhook_endpoints.lock.find_by(id: endpoint_id)
        delivery = application.deliveries.lock.find(item.delivery_id)
        now = Delivery.database_time
        reason = refusal(item, delivery, application, endpoint, now)
        if reason
          item.update!(admission_status: "refused", result_at: now, refusal_reason: reason)
        else
          item.update!(admission_status: "accepted", execution_status: "queued",
            result_at: now, accepted_at: now, destination_url: endpoint.destination_url)
          delivery.update!(status: "pending", current_replay_item: item, current_attempt_id: nil,
            work_kind: "manual_replay", work_due_at: now, work_generation: delivery.work_generation + 1,
            last_enqueued_at: nil)
          AuditRecord.record_operator!(action: "delivery.replay", target_id: item.id, application:)
        end
        item
      end
    end

    def refusal(item, delivery, application, endpoint, now)
      reason = ReplayEligibility.reason(delivery, application:, endpoint:)
      return reason if reason
      return "stale_failure" if delivery.failure_generation != item.expected_failure_generation
      return "destination_changed" if endpoint.destination_revision != item.expected_endpoint_revision

      accepted = DeliveryReplayItem.where(workspace_id: @workspace.id)
        .where("accepted_at > ? AND accepted_at <= ?", now - 1.hour, now)
      return "delivery_rate_limit" if accepted.where(delivery_id: delivery.id).count >= 5
      return "workspace_rate_limit" if accepted.count >= 100

      AdmissionUsage.check_replay!(application)
      nil
    rescue AdmissionUsage::Denied
      "delivery_capacity_full"
    end
  end
end
