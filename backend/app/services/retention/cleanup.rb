module Retention
  class Cleanup
    BATCH_SIZE = 200
    RETENTION_LOCK = 782_016_702

    def self.enabled?
      ENV["HOOKRELAY_RETENTION_ENABLED"] == "1" && Events::Publisher.receipt_mode == "receipt"
    end

    def self.maintenance_enabled?
      AdmissionUsage.enabled? || enabled?
    end

    def self.payload_days
      AdmissionUsage.limit("PAYLOAD_RETENTION_DAYS", 30)
    end

    def self.call(now: Time.current, prune_content: true)
      new(now).call(prune_content:)
    end

    def initialize(now)
      @now = now
      @changed_applications = []
    end

    def call(prune_content:)
      results = {
        diagnostics: purge_diagnostics,
        audit: delete_batch(AuditRecord.where(created_at: ..(@now - days("AUDIT", 180))), :created_at),
        admission_windows: delete_batch(AdmissionUsage.where(window: ..(@now - 10.minutes))
          .where.not(window: AdmissionUsage::STORAGE_WINDOW), :window),
        operator_sessions: purge_sessions,
        login_windows: delete_batch(OperatorLoginWindow.where(expires_at: ..@now), :expires_at)
      }
      if prune_content
        results[:payloads] = expire_payloads
        results[:deliveries] = purge_deliveries
        results[:receipts] = delete_batch(PublishReceipt.where(expires_at: ..@now), :expires_at)
        results[:events] = purge_events
      end
      reconcile_storage
      results
    end

    private

    def days(name, default)
      AdmissionUsage.limit("#{name}_RETENTION_DAYS", default).days
    end

    def expire_payloads
      scope = Event.where(payload_expired_at: nil, created_at: ..(@now - self.class.payload_days.days))
        .where(<<~SQL.squish)
          NOT EXISTS (
            SELECT 1 FROM deliveries WHERE deliveries.event_id = events.id AND (#{AdmissionUsage::OUTSTANDING})
          )
          AND NOT EXISTS (
            SELECT 1 FROM delivery_replay_items JOIN deliveries ON deliveries.id = delivery_replay_items.delivery_id
            WHERE deliveries.event_id = events.id AND (delivery_replay_items.admission_status = 'unfinished'
              OR delivery_replay_items.execution_status IN ('queued', 'processing'))
          )
        SQL
      scope.order(:created_at, :id).limit(BATCH_SIZE).count do |event|
        # The application lock serializes rechecks with replay admission, and the workspace lock also fences
        # confirmation registration before it has acquired an application lock.
        with_application(event.application) do
          event.reload
          next false if event.payload_expired_at? || protected?(event)

          event.update_columns(payload: {}, payload_size_bytes: 0, payload_expired_at: @now)
          @changed_applications << event.application_id
          true
        end
      end
    end

    def protected?(event)
      event.deliveries.where(AdmissionUsage::OUTSTANDING).exists? ||
        DeliveryReplayItem.where(delivery_id: event.deliveries.select(:id))
          .where("admission_status = 'unfinished' OR execution_status IN ('queued', 'processing')").exists?
    end

    def purge_deliveries
      scope = Delivery.where(updated_at: ..(@now - days("DELIVERY", 90)), status: %w[delivered failed],
        unresolved_send_attempt_id: nil)
        .where.not(event_id: PublishReceipt.where("expires_at > ?", @now).select(:event_id))
        .where.not(id: DeliveryReplayItem.where("admission_status = 'unfinished' OR execution_status IN ('queued', " \
"'processing')")
          .select(:delivery_id))
      scope.order(:updated_at, :id).limit(BATCH_SIZE).count do |delivery|
        with_application(delivery.application) do
          current = scope.lock.find_by(id: delivery.id)
          next false unless current

          current.destroy!
          true
        end
      end
    end

    def purge_events
      # Older payloads must first pass the eligibility and redaction checks, and event IDs remain
      # stable while deliveries or idempotency records still reference them.
      scope = Event.where.not(payload_expired_at: nil)
        .where(created_at: ..(@now - days("DELIVERY", 90)))
        .where.not(id: Delivery.select(:event_id)).where.not(id: PublishReceipt.select(:event_id))
      scope.order(:created_at, :id).limit(BATCH_SIZE).count do |event|
        with_application(event.application) do
          changed = scope.where(id: event.id).delete_all.positive?
          @changed_applications << event.application_id if changed
          changed
        end
      end
    end

    def purge_diagnostics
      scope = DeliveryAttempt.where(completed_at: ..(@now - days("DIAGNOSTIC", 7))).where.not(response_excerpt: nil)
      scope.where(id: scope.order(:completed_at, :id).limit(BATCH_SIZE).select(:id)).update_all(response_excerpt: nil)
    end

    def purge_sessions
      sessions = OperatorSession.where(expires_at: ..@now)
        .or(OperatorSession.where(last_seen_at: ..(@now - OperatorSession::IDLE_LIMIT)))
        .or(OperatorSession.where.not(revoked_at: nil))
      delete_batch(sessions, :expires_at)
    end

    def delete_batch(scope, order)
      scope.where(id: scope.reorder(order, :id).limit(BATCH_SIZE).select(:id)).delete_all
    end

    def with_application(application)
      application.workspace.with_lock do
        application.with_lock { yield }
      end
    end

    def reconcile_storage
      @changed_applications.uniq.each do |id|
        AdmissionUsage.with_publish_lock do
          AdmissionUsage.reconcile_storage!(Application.find(id))
        end
      end
    end
  end
end
