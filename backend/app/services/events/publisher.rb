module Events
  class Publisher
    Result = Struct.new(:event, :replay, :idempotency_key, keyword_init: true)
    IDEMPOTENCY_INDEX = "index_events_on_application_id_and_idempotency_key"

    class ArchivedApplicationError < StandardError; end
    class ConflictError < StandardError; end

    def self.call(...)
      new(...).call
    end

    def self.receipt_mode
      mode = ENV.fetch("HOOKRELAY_PUBLISH_RECEIPTS_MODE", Rails.env.production? ? "dual_write" : "legacy")
      return mode if %w[legacy dual_write receipt].include?(mode) && (mode != "legacy" || !Rails.env.production?)

      raise PublishFingerprint::Unavailable, "Invalid publish receipt mode"
    end

    def initialize(application:, event_type:, payload:, idempotency_key: nil)
      @application = application
      @event_type = event_type
      @payload = payload
      @idempotency_key = idempotency_key
    end

    def call
      AdmissionUsage.with_publish_lock do
        @application.with_lock(requires_new: true) do
          raise ArchivedApplicationError if @application.archived?

          @mode = self.class.receipt_mode
          @now = Delivery.database_time
          @payload_bytes = measure_payload if AdmissionUsage.enabled? || @mode != "legacy"
          published = @idempotency_key && lookup_existing
          next published if published

          endpoints = matched_endpoints
          if AdmissionUsage.enabled?
            endpoint_ids = endpoints.limit(AdmissionUsage.limit("MAX_FANOUT", 10) + 1).pluck(:id)
            AdmissionUsage.debit_publish!(@application, fanout: endpoint_ids.size, payload_bytes: @payload_bytes,
at: @now)
            endpoints = endpoints.where(id: endpoint_ids)
          end
          event = insert_event
          PublishReceipt.record!(event, payload: @payload) if @idempotency_key && @mode != "legacy"
          fan_out(event, endpoints)
          AuditRecord.record_operator!(action: "event.test_publish", target_id: event.id, application: @application)
          result(event, replay: false)
        end
      end
    rescue ActiveRecord::RecordNotUnique => error
      constraint = error.cause&.result&.error_field(PG::Result::PG_DIAG_CONSTRAINT_NAME)
      raise unless @idempotency_key && constraint == IDEMPOTENCY_INDEX

      legacy_replay(@application.events.find_by!(idempotency_key: @idempotency_key))
    rescue ActiveRecord::RangeError, ActiveRecord::StatementInvalid => error
      raise unless error.cause.is_a?(PG::NumericValueOutOfRange)

      raise PublishInput::Error.new(:validation_failed, "Event data contains a number outside the supported range", 422)
    end

    private

    def measure_payload
      # Validate numeric/storage limits using the same type as persistence without loading the raw body from SQL.
      bind = ActiveRecord::Relation::QueryAttribute.new("payload", @payload.to_json, ActiveRecord::Type::String.new)
      Event.with_connection { |connection|
 connection.select_value("SELECT pg_column_size($1::jsonb)", "Event size", [ bind ]) }
    end

    def lookup_existing
      event = @application.events.find_by(idempotency_key: @idempotency_key)
      return event && legacy_replay(event) if @mode != "receipt"

      receipt = PublishReceipt.find_by(application: @application, idempotency_key: @idempotency_key)
      if receipt && receipt.expires_at > @now
        raise ConflictError unless receipt.equivalent?(@event_type, @payload)

        return result(receipt.event, replay: true)
      end

      if !receipt && event && event.created_at + PublishReceipt::WINDOW > @now
        existing = legacy_replay(event)
        PublishReceipt.record!(event)
        return existing
      end

      receipt&.destroy!
      # Release the legacy uniqueness guard while preserving the old event and any protected delivery work.
      event&.update_columns(idempotency_key: nil)
      nil
    end

    def insert_event
      fields = { event_type: @event_type, payload: @payload, idempotency_key: @idempotency_key, created_at: @now }
      fields[:payload_size_bytes] = @payload_bytes unless @payload_bytes.nil?
      @application.events.create!(fields)
    end

    def legacy_replay(event)
      raise ConflictError unless event.event_type == @event_type && @application.events.where(id: event.id,
        payload: @payload).exists?

      result(event, replay: true)
    end

    def result(event, replay:)
      Result.new(event:, replay:, idempotency_key: @idempotency_key)
    end

    def matched_endpoints
      @application.webhook_endpoints.where(status: "active").joins(:event_subscriptions)
        .where(event_subscriptions: { event_type: @event_type })
        .select(
          :id, :destination_url, :destination_revision, :retries_enabled, :max_attempts,
          :initial_delay_seconds, :max_delay_seconds
        ).distinct
    end

    def fan_out(event, endpoints = matched_endpoints)
      policy = Deliveries::RetryPolicy.read(@application)
      Delivery.with_connection do |connection|
        connection.execute(<<~SQL)
          INSERT INTO deliveries (id, event_id, webhook_endpoint_id, application_id, status, destination_url,
            original_destination_revision, engine_version, work_kind, work_generation, work_due_at, policy_snapshot, created_at, updated_at)
          SELECT gen_random_uuid(), #{connection.quote(event.id)}, subscribers.id, #{connection.quote(event.application_id)},
            'pending', subscribers.destination_url, subscribers.destination_revision, 6, 'initial', 1, CURRENT_TIMESTAMP,
            jsonb_build_object(
              'enabled', COALESCE(subscribers.retries_enabled, #{connection.quote(policy.fetch("enabled"))}),
              'max_attempts', COALESCE(subscribers.max_attempts, #{connection.quote(policy.fetch("max_attempts"))}),
              'initial_delay_seconds', COALESCE(subscribers.initial_delay_seconds, #{connection.quote(policy.fetch("initial_delay_seconds"))}),
              'max_delay_seconds', COALESCE(subscribers.max_delay_seconds, #{connection.quote(policy.fetch("max_delay_seconds"))})
            ), CURRENT_TIMESTAMP, CURRENT_TIMESTAMP
          FROM (#{endpoints.to_sql}) AS subscribers
          ON CONFLICT (event_id, webhook_endpoint_id) DO NOTHING
        SQL
      end
    end
  end
end
