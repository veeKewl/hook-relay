require "sidekiq/api"

module Deliveries
  class OperationalStatus
    def self.call
      database = database_status
      {
        admission: database,
        database: database,
        queue: queue_status,
        delivery: database == "ready" ? delivery_status : nil
      }
    end

    def self.database_status
      ActiveRecord::Base.connection_pool.with_connection do |connection|
        connection.select_value("SELECT 1")
        ActiveRecord::Base.connection_pool.migration_context.needs_migration? ? "migration_required" : "ready"
      end
    rescue ActiveRecord::ActiveRecordError
      "unavailable"
    end

    def self.queue_status
      workers = Sidekiq::ProcessSet.new(false).size
      queue = Sidekiq::Queue.new
      { status: workers.positive? ? "ready" : "worker_unavailable", workers: workers,
        depth: queue.size, oldest_seconds: queue.latency.round }
    rescue RedisClient::Error, ConnectionPool::TimeoutError
      { status: "unavailable" }
    end

    def self.delivery_status
      statuses = Delivery.group(:status).count
      delivered = statuses.fetch("delivered", 0)
      failed = statuses.fetch("failed", 0)
      total_terminal = delivered + failed
      oldest_due_at = Delivery.where.not(work_due_at: nil).minimum(:work_due_at)
      {
        failed: failed,
        scheduled: statuses.fetch("scheduled", 0),
        success_rate: total_terminal.positive? ? (100.0 * delivered / total_terminal).round(2) : nil,
        oldest_due_seconds: oldest_due_at ? [ (Time.current - oldest_due_at).floor, 0 ].max : nil
      }
    rescue ActiveRecord::ActiveRecordError
      nil
    end
  end
end
