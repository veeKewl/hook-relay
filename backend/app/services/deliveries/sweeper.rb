module Deliveries
  class Sweeper
    POLL_INTERVAL = 5
    ENQUEUE_DEDUP_WINDOW = 15.seconds
    BATCH_SIZE = 100

    class << self
      def start_after_schema_check!
        ActiveRecord::Migration.check_all_pending!
        start!
      rescue ActiveRecord::PendingMigrationError => error
        raise ActiveRecord::PendingMigrationError.new(
          "Delivery worker cannot start until database migrations are applied. Run docker compose exec backend bin/rails db:migrate, then start Sidekiq.\n#{error.message}"
        )
      end

      def start!
        return if @threads&.any?(&:alive?)

        @running = true
        @threads = [ Thread.new { run_loop(:dispatch) }, Thread.new { run_loop(:expire) } ]
      end

      def stop!
        @running = false
        @threads&.each { |thread| thread.join(POLL_INTERVAL + 5) }
      end

      def dispatch
        reserved_at, ids = in_rails { reserve_batch }
        ids.each do |id|
          release_reservation(id, reserved_at) unless DeliveryJob.perform_async(id)
        rescue ConnectionPool::TimeoutError => error
          release_reservation(id, reserved_at)
          log_error("enqueue", error, delivery_id: id)
        rescue StandardError => error
          log_error("enqueue", error, delivery_id: id)
        end
      end

      def expire
        in_rails do
          now = Delivery.database_time
          ids = Delivery.where(status: "processing")
            .where("(attempts_count = 1 AND last_attempt_started_at <= ?) OR (attempts_count >= 2 AND last_attempt_started_at <= ?)",
              now - Delivery::INITIAL_RECOVERY_DEADLINE, now - Delivery::STALENESS_THRESHOLD)
            .order(Arel.sql(<<~SQL.squish, Delivery::INITIAL_RECOVERY_DEADLINE.to_i, Delivery::STALENESS_THRESHOLD.to_i), :id)
              last_attempt_started_at + (CASE WHEN attempts_count = 1 THEN CAST(? AS integer) ELSE CAST(? AS integer) END) * INTERVAL '1 second'
            SQL
            .limit(BATCH_SIZE).pluck(:id)
          ids.each do |id|
            delivery = Delivery.expire_processing(id)
            Dispatcher.log(delivery, outcome: "failed", error_category: "interrupted") if delivery
          end
        end
      end

      private

      def run_loop(action)
        while @running
          begin
            public_send(action)
          rescue StandardError => error
            log_error(action, error)
          end
          sleep POLL_INTERVAL if @running
        end
      end

      def in_rails(&block)
        Rails.application.executor.wrap do
          Delivery.with_connection(prevent_permanent_checkout: true, &block)
        end
      end

      def reserve_batch
        Delivery.transaction do
          now = Delivery.database_time
          ids = Delivery.joins("LEFT JOIN delivery_attempts AS old_attempt ON old_attempt.id = deliveries.current_attempt_id AND old_attempt.delivery_id = deliveries.id")
            .where("last_enqueued_at IS NULL OR last_enqueued_at <= ?", now - ENQUEUE_DEDUP_WINDOW)
            .where(<<~SQL.squish, now - Delivery::STALENESS_THRESHOLD, now - Delivery::INITIAL_RECOVERY_DEADLINE)
              deliveries.status = 'pending' OR (
                deliveries.status = 'processing' AND attempts_count = 1
                AND last_attempt_started_at <= ? AND last_attempt_started_at > ?
                AND old_attempt.id IS NOT NULL AND old_attempt.completed_at IS NULL
                AND (old_attempt.send_authorized_at IS NULL OR old_attempt.transport_closed_at IS NOT NULL)
              )
            SQL
            .order(Arel.sql("last_enqueued_at ASC NULLS FIRST"), "deliveries.created_at", "deliveries.id")
            .limit(BATCH_SIZE).lock("FOR UPDATE OF deliveries SKIP LOCKED").pluck("deliveries.id")
          Delivery.where(id: ids).update_all(last_enqueued_at: now)
          [ now, ids ]
        end
      end

      def release_reservation(id, reserved_at)
        in_rails { Delivery.where(id: id, last_enqueued_at: reserved_at).update_all(last_enqueued_at: nil) }
      end

      def log_error(action, error, **details)
        Rails.logger.error({ component: "Deliveries::Sweeper", action: action, error_type: error.class.name, **details }.to_json)
      end
    end
  end
end
