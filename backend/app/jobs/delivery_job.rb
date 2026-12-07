# Sidekiq's own automatic re-execution is explicitly NOT the recovery
# mechanism for a stuck delivery (spec US3-S7, research.md §3) — only
# Deliveries::Sweeper's staleness detection ever triggers a further
# attempt. `retry: 0` sends a failed job to the dead set once (giving
# Constitution Principle VIII visibility) instead of Sidekiq silently
# re-running it an uncounted number of times.
class DeliveryJob
  include Sidekiq::Job
  sidekiq_options retry: 0

  def perform(delivery_id)
    Deliveries::Dispatcher.new(delivery_id).call
  end
end
