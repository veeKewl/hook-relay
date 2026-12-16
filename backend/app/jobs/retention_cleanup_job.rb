class RetentionCleanupJob
  include Sidekiq::Job

  sidekiq_options retry: 0

  def perform
    return unless Retention::Cleanup.maintenance_enabled?

    ApplicationRecord.with_connection do |connection|
      acquired = connection.select_value("SELECT pg_try_advisory_lock(#{Retention::Cleanup::RETENTION_LOCK})")
      next unless acquired

      begin
        results = Retention::Cleanup.call(prune_content: Retention::Cleanup.enabled?)
        Rails.logger.info(results.merge(component: "Retention::Cleanup", outcome: "completed").to_json)
      ensure
        connection.select_value("SELECT pg_advisory_unlock(#{Retention::Cleanup::RETENTION_LOCK})")
      end
    end
  end
end
