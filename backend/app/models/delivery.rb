class Delivery < ApplicationRecord
  STATUSES = %w[pending processing scheduled delivered failed].freeze
  TERMINAL_STATUSES = %w[delivered failed].freeze
  MAX_ATTEMPTS = 2
  STALENESS_THRESHOLD = 30.seconds
  INITIAL_RECOVERY_DEADLINE = 90.seconds

  self.filter_attributes += [ :destination_url ]

  belongs_to :event
  belongs_to :webhook_endpoint
  belongs_to :application
  belongs_to :current_replay_item, class_name: "DeliveryReplayItem", optional: true
  has_many :attempts, class_name: "DeliveryAttempt", dependent: :destroy
  has_many :original_attempts, -> { where.not(origin: "manual_replay").or(where(origin: nil)).order(:attempt_number) },
    class_name: "DeliveryAttempt"
  has_many :replay_items, class_name: "DeliveryReplayItem", dependent: :destroy
  before_destroy :clear_dispatch_links, prepend: true

  def terminal?
    TERMINAL_STATUSES.include?(status)
  end

  def self.claim(delivery_id)
    transaction do
      delivery = lock.find_by(id: delivery_id, engine_version: 5, work_kind: nil)
      next unless delivery

      now = database_time
      if delivery.status == "processing"
        attempt = delivery.current_open_attempt
        next unless delivery.recoverable?(attempt, now)

        attempt.update!(outcome: "failed", error_category: "interrupted", completed_at: now)
      else
        next unless delivery.status == "pending" && delivery.attempts_count.zero?
      end

      attempt = delivery.attempts.create!(
        attempt_number: delivery.attempts_count + 1,
        destination_url: delivery.destination_url,
        started_at: now
      )
      delivery.update!(status: "processing", current_attempt_id: attempt.id,
        attempts_count: attempt.attempt_number, last_attempt_started_at: now, updated_at: now)
      attempt.id
    end
  end

  def self.authorize_send(delivery_id, attempt_id)
    update_current(delivery_id, attempt_id) do |delivery, attempt, now|
      next false if attempt.send_authorized_at || delivery.last_attempt_started_at <= now - STALENESS_THRESHOLD

      attempt.update!(send_authorized_at: now)
      true
    end
  end

  # This check never grants a new send. The transport invokes it again before POST.
  def self.send_allowed?(delivery_id, attempt_id)
    with_connection(prevent_permanent_checkout: true) do
      joins("INNER JOIN delivery_attempts AS active_attempt ON active_attempt.id = deliveries.current_attempt_id AND " \
        "active_attempt.delivery_id = deliveries.id")
        .where(id: delivery_id, status: "processing", current_attempt_id: attempt_id)
        .where("active_attempt.send_authorized_at IS NOT NULL AND active_attempt.completed_at IS NULL")
        .where("last_attempt_started_at > clock_timestamp() - (? * INTERVAL '1 second')", STALENESS_THRESHOLD.to_i)
        .exists?
    end
  end

  def self.record_transport_closure(delivery_id, attempt_id, request_started_at: nil)
    recorded = update_current(delivery_id, attempt_id) do |_delivery, attempt, now|
      next false unless attempt.send_authorized_at

      attempt.update!(transport_closed_at: now, request_started_at: request_started_at)
      true
    end
    return true if recorded

    attempt = DeliveryAttempt.find_by(id: attempt_id, delivery_id: delivery_id)
    return false unless attempt&.completed_at

    Deliveries::AttemptFinalizer.record_closure(attempt) || false
  end

  def self.complete_attempt(delivery_id:, attempt_id:, outcome:, **attributes)
    update_current(delivery_id, attempt_id) do |delivery, attempt, now|
      attempt.update!(**attributes, outcome: outcome, completed_at: now)
      if outcome == "failed"
        Deliveries::AttemptFinalizer.fail_delivery!(delivery, now, "permanent_failure")
      else
        delivery.update!(status: outcome, updated_at: now)
      end
      true
    end
  end

  def self.expire_processing(delivery_id)
    transaction do
      delivery = lock.find_by(id: delivery_id, status: "processing", processing_expires_at: nil)
      next unless delivery&.last_attempt_started_at

      now = database_time
      deadline = delivery.attempts_count >= MAX_ATTEMPTS ? STALENESS_THRESHOLD : INITIAL_RECOVERY_DEADLINE
      next if delivery.last_attempt_started_at > now - deadline

      attempt = delivery.current_open_attempt
      unresolved = attempt&.send_authorized_at && !attempt.transport_closed_at ? attempt.id : nil
      delivery.attempts.where(completed_at: nil)
        .update_all(outcome: "failed", error_category: "interrupted", completed_at: now)
      Deliveries::AttemptFinalizer.fail_delivery!(delivery, now, "outcome_unknown", unresolved:)
      delivery
    end
  end

  def current_open_attempt
    attempts.find_by(id: current_attempt_id, completed_at: nil)
  end

  def recoverable?(attempt, now)
    return false unless attempts_count == 1 && attempt && last_attempt_started_at

    last_attempt_started_at <= now - STALENESS_THRESHOLD &&
      last_attempt_started_at > now - INITIAL_RECOVERY_DEADLINE &&
      (attempt.send_authorized_at.nil? || attempt.transport_closed_at.present?)
  end

  def self.update_current(delivery_id, attempt_id)
    transaction do
      delivery = lock.find_by(id: delivery_id, status: "processing", current_attempt_id: attempt_id)
      attempt = delivery&.current_open_attempt
      next false unless attempt

      yield delivery, attempt, database_time
    end
  end

  def self.database_time
    with_connection { |connection| connection.select_value("SELECT clock_timestamp()") }
  end

  private

  def clear_dispatch_links
    update_columns(unresolved_send_attempt_id: nil, current_replay_item_id: nil)
  end

  private_class_method :update_current
end
