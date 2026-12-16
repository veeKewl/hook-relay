class AdmissionUsage < ApplicationRecord
  STORAGE_WINDOW = Time.utc(1970).freeze
  OUTSTANDING = "status IN ('pending', 'scheduled', 'processing') OR unresolved_send_attempt_id IS NOT NULL".freeze
  PUBLISH_LOCK = 782_016_701

  belongs_to :application, optional: true
  belongs_to :workspace, optional: true

  class Denied < StandardError
    attr_reader :retry_after

    def initialize(message, retry_after: nil)
      super(message)
      @retry_after = retry_after
    end
  end

  def self.enabled?
    Rails.env.production? || ENV["HOOKRELAY_ADMISSION_ENABLED"] == "1"
  end

  def self.limit(name, default)
    value = Integer(ENV.fetch("HOOKRELAY_#{name}", default.to_s), 10)
    raise ArgumentError, "Invalid admission limit #{name}" unless value.positive?

    value
  end

  def self.with_publish_lock
    transaction do
      with_connection { |connection| connection.execute("SELECT pg_advisory_xact_lock(#{PUBLISH_LOCK})") } if enabled?
      yield
    end
  end

  def self.debit_publish!(application, fanout:, payload_bytes:, at:)
    return unless enabled?

    raise Denied, "Event matches too many destinations" if fanout > limit("MAX_FANOUT", 10)

    window = at.change(sec: 0)
    retry_after = (window + 1.minute - at).ceil
    scopes(application).each do |scope, attributes, relation, rates|
      label, events_per_minute, outstanding, bytes, retained = rates
      quota = lock_counter(scope, window, attributes)
      if quota.event_count >= limit("#{label}_EVENTS_PER_MINUTE", events_per_minute)
        raise Denied.new("Publish rate exceeded", retry_after:)
      end
      if fanout.positive? && relation.where(OUTSTANDING).limit(limit("#{label}_OUTSTANDING", outstanding))
          .count + fanout > limit("#{label}_OUTSTANDING", outstanding)
        raise Denied, "Outstanding delivery capacity is full"
      end

      storage = lock_storage(scope, attributes)
      if storage.payload_bytes + payload_bytes > limit("#{label}_PAYLOAD_BYTES", bytes)
        raise Denied, "Event payload storage capacity is full"
      end
      if storage.event_count >= limit("#{label}_RETAINED_EVENTS", retained)
        raise Denied, "Retained event capacity is full"
      end

      quota.update!(event_count: quota.event_count + 1, payload_bytes: quota.payload_bytes + payload_bytes)
      storage.update!(event_count: storage.event_count + 1, payload_bytes: storage.payload_bytes + payload_bytes)
    end
  end

  def self.check_replay!(application)
    return unless enabled?

    scopes(application).each do |_scope, _attributes, relation, rates|
      label, _, outstanding = rates
      maximum = limit("#{label}_OUTSTANDING", outstanding)
      if relation.where(OUTSTANDING).limit(maximum).count >= maximum
        raise Denied, "Outstanding delivery capacity is full"
      end
    end
  end

  def self.reconcile_storage!(application)
    return unless enabled?

    scopes(application).each do |scope, attributes, _relation, _limits|
      counter = lock_storage(scope, attributes)
      counter.update!(actual_storage(attributes))
    end
  end

  def self.check_endpoint!(application)
    return unless enabled?

    if application.webhook_endpoints.limit(limit("MAX_ENDPOINTS", 50)).count >= limit("MAX_ENDPOINTS", 50)
      raise Denied, "Endpoint capacity is full"
    end
  end

  def self.check_ingress!(source, at:)
    window = at.change(sec: 0)
    transaction do
      increment_ingress("ingress:installation", window, at, limit("INGRESS_GLOBAL_REQUESTS_PER_MINUTE", 4_800))
      increment_ingress("ingress:#{source}", window, at, limit("INGRESS_REQUESTS_PER_MINUTE", 900))
    end
  end

  def self.increment_ingress(scope, window, at, maximum)
    quota = lock_counter(scope, window, {})
    if quota.event_count >= maximum
      raise Denied.new("Request rate exceeded", retry_after: (window + 1.minute - at).ceil)
    end

    quota.update!(event_count: quota.event_count + 1)
  end
  private_class_method :increment_ingress

  def self.scopes(application)
    [
      [ "installation", {}, Delivery.all, [ "INSTALL", 2_400, 10_000, 2.gigabytes, 100_000 ] ],
      [ "workspace:#{application.workspace_id}", { workspace_id: application.workspace_id },
        Delivery.where(application_id: application.workspace.applications.select(:id)),
        [ "WORKSPACE", 1_200, 5_000, 512.megabytes, 60_000 ] ],
      [ "application:#{application.id}", { application_id: application.id }, application.deliveries,
        [ "APP", 600, 2_000, 256.megabytes, 25_000 ] ]
    ]
  end
  private_class_method :scopes

  def self.lock_counter(scope, window, attributes)
    insert_all([ attributes.merge(scope:, window:) ], unique_by: %i[scope window])
    lock.find_by!(scope:, window:)
  end
  private_class_method :lock_counter

  def self.lock_storage(scope, attributes)
    existing = lock.find_by(scope:, window: STORAGE_WINDOW)
    existing || create!(attributes.merge(scope:, window: STORAGE_WINDOW).merge(actual_storage(attributes)))
  end
  private_class_method :lock_storage

  def self.actual_storage(attributes)
    events = Event.all
    events = events.where(application_id: attributes[:application_id]) if attributes[:application_id]
    if attributes[:workspace_id]
      events = events.where(application_id: Application.where(workspace_id: attributes[:workspace_id]).select(:id))
    end
    event_count, payload_bytes = events.pick(
      Arel.sql("count(*)"),
      Arel.sql("COALESCE(sum(COALESCE(payload_size_bytes, pg_column_size(payload))) FILTER (WHERE payload_expired_at " \
"IS NULL), 0)")
    )
    { event_count:, payload_bytes: }
  end
  private_class_method :actual_storage
end
