# One logical "this event should go to this endpoint" record (spec
# FR-012–FR-015, FR-032–FR-037). Status transitions only ever happen via
# the atomic .claim / .force_fail_if_exhausted class methods below
# (research.md §2 of specs/003-event-ingestion-delivery) — never a plain
# ActiveRecord#update.
class Delivery < ApplicationRecord
  STATUSES = %w[pending processing delivered failed].freeze
  TERMINAL_STATUSES = %w[delivered failed].freeze

  MAX_ATTEMPTS = 2
  STALENESS_THRESHOLD = 30.seconds

  belongs_to :event
  belongs_to :webhook_endpoint
  belongs_to :application
  has_many :attempts, class_name: "DeliveryAttempt", dependent: :destroy

  def terminal?
    TERMINAL_STATUSES.include?(status)
  end

  # Claims this delivery for processing: pending -> processing, or a stale
  # processing row (attempts_count < MAX_ATTEMPTS) -> processing again, as
  # exactly one more attempt. Returns the new DeliveryAttempt's id, or nil
  # if nothing was claimed (already claimed by another worker, not yet
  # stale, or already at the attempt cap).
  def self.claim(delivery_id)
    new_attempt_id = SecureRandom.uuid
    stale_before = STALENESS_THRESHOLD.ago

    transaction do
      claimed = where(id: delivery_id)
        .where("attempts_count < ?", MAX_ATTEMPTS)
        .where("status = 'pending' OR (status = 'processing' AND last_attempt_started_at < ?)", stale_before)
        .update_all(
          status: "processing",
          current_attempt_id: new_attempt_id,
          attempts_count: Arel.sql("attempts_count + 1"),
          last_attempt_started_at: Time.current
        )
      next nil if claimed.zero?

      delivery = lock.find(delivery_id)

      dangling_id = delivery.attempts.where(completed_at: nil).where.not(id: new_attempt_id).pick(:id)
      if dangling_id
        DeliveryAttempt.where(id: dangling_id, completed_at: nil)
          .update_all(outcome: "failed", error_category: "interrupted", completed_at: Time.current)
      end

      DeliveryAttempt.create!(
        id: new_attempt_id, delivery_id: delivery_id,
        attempt_number: delivery.attempts_count, destination_url: delivery.destination_url,
        started_at: Time.current
      )
      new_attempt_id
    end
  end

  # For a stale, already-exhausted (attempts_count == MAX_ATTEMPTS)
  # processing row: marks it failed/"interrupted" and closes its dangling
  # attempt. A single guarded UPDATE, not a plain Delivery#update, so a
  # genuinely-still-in-flight attempt that finishes late (e.g. a paused
  # worker resuming) can never reverse this terminal status (FR-033).
  def self.force_fail_if_exhausted(delivery_id)
    stale_before = STALENESS_THRESHOLD.ago

    transaction do
      moved_to_failed = where(id: delivery_id, attempts_count: MAX_ATTEMPTS, status: "processing")
        .where("last_attempt_started_at < ?", stale_before)
        .update_all(status: "failed")
      next if moved_to_failed.zero?

      find(delivery_id).attempts.where(completed_at: nil)
        .update_all(outcome: "failed", error_category: "interrupted", completed_at: Time.current)
    end
  end

  # Records a real (non-interrupted) outcome for the given attempt, only if
  # it is still the delivery's current attempt (the fencing-token guard,
  # research.md §2) — a late-finishing stale attempt can never overwrite a
  # newer one's outcome.
  def self.complete_attempt(delivery_id:, attempt_id:, outcome:, http_status: nil, duration_ms: nil, error_category: nil, response_excerpt: nil)
    transaction do
      attempt_closed = DeliveryAttempt.where(id: attempt_id, completed_at: nil).update_all(
        outcome: outcome, http_status: http_status, duration_ms: duration_ms,
        error_category: error_category, response_excerpt: response_excerpt,
        completed_at: Time.current
      )
      next if attempt_closed.zero?

      where(id: delivery_id, current_attempt_id: attempt_id, status: "processing")
        .update_all(status: outcome)
    end
  end
end
