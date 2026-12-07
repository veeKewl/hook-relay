module Deliveries
  # Polls Postgres directly on a fixed interval and decides what needs a
  # DeliveryJob run — it never claims or completes a delivery itself
  # (research.md §3 of specs/003-event-ingestion-delivery). This is the
  # durability mechanism for "database-to-queue": the deliveries table
  # itself is the outbox.
  class Sweeper
    POLL_INTERVAL = 15
    PENDING_GRACE_PERIOD = 10.seconds
    ENQUEUE_DEDUP_WINDOW = 60.seconds

    class << self
      def start!
        return if @thread&.alive?

        @running = true
        @thread = Thread.new { run_loop }
      end

      def stop!
        @running = false
        @thread&.join(POLL_INTERVAL + 5)
        @thread = nil
      end

      private

      def run_loop
        while @running
          tick
          sleep POLL_INTERVAL
        end
      end

      def tick
        Rails.application.executor.wrap { sweep }
      rescue StandardError => e
        Rails.logger.error("[Deliveries::Sweeper] tick failed: #{e.message}")
      end

      def sweep
        sweep_pending
        sweep_stale_processing
      end

      def sweep_pending
        Delivery.where(status: "pending")
                .where("created_at < ?", PENDING_GRACE_PERIOD.ago)
                .find_each { |delivery| enqueue(delivery) }
      end

      def sweep_stale_processing
        stale_before = Delivery::STALENESS_THRESHOLD.ago

        Delivery.where(status: "processing")
                .where("last_attempt_started_at < ?", stale_before)
                .find_each do |delivery|
          if delivery.attempts_count < Delivery::MAX_ATTEMPTS
            enqueue(delivery)
          else
            Delivery.force_fail_if_exhausted(delivery.id)
          end
        end
      end

      # A small CAS so a backlog of ticks (or several Sidekiq processes)
      # doesn't pile up redundant enqueues for the same delivery — a
      # queue-growth optimization only, not a correctness mechanism
      # (claim's own CAS is what actually prevents a double-send).
      def enqueue(delivery)
        claimed = Delivery.where(id: delivery.id)
                           .where("last_enqueued_at IS NULL OR last_enqueued_at < ?", ENQUEUE_DEDUP_WINDOW.ago)
                           .update_all(last_enqueued_at: Time.current)
        return if claimed.zero?

        DeliveryJob.perform_async(delivery.id)
      rescue StandardError => e
        Rails.logger.error("[Deliveries::Sweeper] failed to enqueue delivery #{delivery.id}: #{e.message}")
      end
    end
  end
end
