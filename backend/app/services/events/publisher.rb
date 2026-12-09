module Events
  class Publisher
    Result = Struct.new(:event, :replay, keyword_init: true)
    IDEMPOTENCY_INDEX = "index_events_on_application_id_and_idempotency_key"

    class ArchivedApplicationError < StandardError; end
    class ConflictError < StandardError; end

    def self.call(...)
      new(...).call
    end

    def initialize(application:, event_type:, payload:, idempotency_key: nil)
      @application = application
      @event_type = event_type
      @payload = payload
      @idempotency_key = idempotency_key
    end

    def call
      @application.with_lock(requires_new: true) do
        raise ArchivedApplicationError if @application.archived?
        if @idempotency_key && (existing = @application.events.find_by(idempotency_key: @idempotency_key))
          next replay(existing)
        end

        event = insert_event
        fan_out(event)
        Result.new(event: event, replay: false)
      end
    rescue ActiveRecord::RecordNotUnique => error
      constraint = error.cause&.result&.error_field(PG::Result::PG_DIAG_CONSTRAINT_NAME)
      raise unless @idempotency_key && constraint == IDEMPOTENCY_INDEX

      replay(@application.events.find_by!(idempotency_key: @idempotency_key))
    rescue ActiveRecord::RangeError, ActiveRecord::StatementInvalid => error
      raise unless error.cause.is_a?(PG::NumericValueOutOfRange)

      raise PublishInput::Error.new(:validation_failed, "Event data contains a number outside the supported range", 422)
    end

    private

    def insert_event
      @application.events.create!(
        event_type: @event_type, payload: @payload, idempotency_key: @idempotency_key, created_at: Time.current
      )
    end

    def replay(event)
      raise ConflictError unless event.event_type == @event_type && @application.events.where(id: event.id,
        payload: @payload).exists?

      Result.new(event: event, replay: true)
    end

    def fan_out(event)
      endpoints = @application.webhook_endpoints.where(status: "active").joins(:event_subscriptions)
        .where(event_subscriptions: { event_type: event.event_type })
        .select(
          :id, :destination_url, :destination_revision, :retries_enabled, :max_attempts,
          :initial_delay_seconds, :max_delay_seconds
        ).distinct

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
