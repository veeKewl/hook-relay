module Events
  # Validates, durably persists, and (synchronously, in the same
  # transaction) fans an Event out to Delivery records for every currently
  # eligible subscribed WebhookEndpoint (spec FR-001–FR-015; research.md
  # §1, §5). Shared by both publish paths — the application-API-key
  # ingestion endpoint and the dashboard's workspace-token test-publish
  # route — so "the application" is the only thing that differs between
  # callers.
  class Publisher
    Result = Struct.new(:event, :replay, keyword_init: true)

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
      raise ArchivedApplicationError if @application.archived?

      event = nil
      replay = false
      delivery_ids = []

      ActiveRecord::Base.transaction do
        event, replay = insert_event_with_idempotency

        # An application archived in the race window between acceptance and
        # matching (spec Edge Cases) creates no delivery records, exactly
        # like zero eligible subscribers — re-check here, not only at the
        # top of #call.
        delivery_ids = fan_out(event) unless replay || @application.reload.archived?
      end

      enqueue_deliveries(delivery_ids)

      Result.new(event: event, replay: replay)
    end

    private

    # Isolated in its own savepoint (`requires_new: true`) so a
    # RecordNotUnique here rolls back only this insert, not the outer
    # transaction — letting the conflict/replay resolution below run
    # against a still-usable connection (research.md §5).
    def insert_event_with_idempotency
      event = Event.new(
        application: @application, event_type: @event_type,
        payload: @payload, idempotency_key: @idempotency_key, created_at: Time.current
      )

      ActiveRecord::Base.transaction(requires_new: true) { event.save! }
      [ event, false ]
    rescue ActiveRecord::RecordNotUnique
      resolve_idempotency_conflict
    end

    def resolve_idempotency_conflict
      existing = Event.find_by!(application: @application, idempotency_key: @idempotency_key)

      if existing.event_type == @event_type && existing.payload == @payload
        [ existing, true ]
      else
        raise ConflictError
      end
    end

    # Subscription matching and delivery-record creation (spec FR-012–FR-015)
    # — implemented in full alongside the Delivery/DeliveryAttempt models.
    def fan_out(event)
      endpoints = WebhookEndpoint
        .where(application_id: event.application_id, status: "active")
        .joins(:event_subscriptions)
        .where(event_subscriptions: { event_type: event.event_type })
        .distinct

      rows = endpoints.map do |endpoint|
        {
          id: SecureRandom.uuid,
          event_id: event.id,
          webhook_endpoint_id: endpoint.id,
          application_id: event.application_id,
          status: "pending",
          destination_url: endpoint.destination_url,
          created_at: Time.current,
          updated_at: Time.current
        }
      end

      return [] if rows.empty?

      Delivery.insert_all(rows, unique_by: %i[event_id webhook_endpoint_id])
      rows.map { |row| row[:id] }
    end

    # After the transaction commits: hand each delivery to the background
    # queue. A failure here (e.g. Redis unreachable) is caught and logged,
    # never raised to the client — the row is already `pending` and the
    # sweeper will find it (spec FR-017, research.md §3).
    def enqueue_deliveries(delivery_ids)
      delivery_ids.each do |delivery_id|
        DeliveryJob.perform_async(delivery_id)
      rescue StandardError => e
        Rails.logger.error("[Events::Publisher] failed to enqueue delivery #{delivery_id}: #{e.message}")
      end
    end
  end
end
