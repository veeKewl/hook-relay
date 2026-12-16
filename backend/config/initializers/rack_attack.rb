class Rack::Attack
  Rack::Attack.cache.store = ActiveSupport::Cache::MemoryStore.new

  # Open Phase 6 delivery views poll separate status and history resources.
  # Keep those authorized read routes in their own bounded IP budget.
  def self.delivery_dashboard_read?(request)
    request.get? && request.path.match?(%r{\A/api/v3/(?:deliveries|failed_deliveries|delivery_metrics)(?:/|\z)})
  end

  throttle("delivery dashboard reads by ip", limit: 1200, period: 5.minutes) do |request|
    request.ip if !AdmissionUsage.enabled? && Rack::Attack.delivery_dashboard_read?(request)
  end

  throttle("requests by ip", limit: 300, period: 5.minutes) do |request|
    request.ip unless AdmissionUsage.enabled? || Rack::Attack.delivery_dashboard_read?(request)
  end
end
