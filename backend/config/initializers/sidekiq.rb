redis_url = ENV.fetch("REDIS_URL", "redis://localhost:6379/0")

Sidekiq.configure_server do |config|
  config.redis = { url: redis_url, network_timeout: 2, pool_timeout: 2 }

  config.on(:startup) { Deliveries::Sweeper.start_after_schema_check! }
  config.on(:shutdown) { Deliveries::Sweeper.stop! }
end

Sidekiq.configure_client do |config|
  config.redis = { url: redis_url, network_timeout: 2, pool_timeout: 2 }
end
