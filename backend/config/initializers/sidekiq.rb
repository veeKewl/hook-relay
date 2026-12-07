redis_url = ENV.fetch("REDIS_URL", "redis://localhost:6379/0")

Sidekiq.configure_server do |config|
  config.redis = { url: redis_url }

  # The database-to-queue durability mechanism (specs/003-event-ingestion-delivery
  # research.md §3): one in-process thread per Sidekiq server process,
  # polling Postgres directly — not depending on Redis to keep running.
  config.on(:startup) { Deliveries::Sweeper.start! }
  config.on(:shutdown) { Deliveries::Sweeper.stop! }
end

Sidekiq.configure_client do |config|
  config.redis = { url: redis_url }
end
