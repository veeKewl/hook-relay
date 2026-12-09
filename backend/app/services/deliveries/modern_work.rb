module Deliveries
  class ModernWork
    def initialize(delivery_id, application_id, generation)
      @delivery_id = delivery_id
      @application_id = application_id
      @generation = generation
    end

    def claim
      with_target do |delivery, application, endpoint, now|
        next unless delivery.status.in?(%w[pending scheduled]) &&
          delivery.work_generation == @generation && delivery.work_due_at &&
          delivery.work_due_at <= now && delivery.unresolved_send_attempt_id.nil?

        failure = blocked_reason(delivery, application, endpoint)
        if failure
          AttemptFinalizer.fail_delivery!(delivery, now, failure, replay_status: "canceled")
          next
        end

        replay = delivery.current_replay_item
        recovery = delivery.work_kind == "interruption_recovery"
        origin = recovery ? "automatic_retry" : delivery.work_kind
        recoverable = !replay && !recovery
        attempt = delivery.attempts.create!(
          attempt_number: delivery.attempts_count + 1, origin:, interruption_recovery: recovery,
          started_at: now, destination_url: replay&.destination_url || delivery.destination_url,
          replay_item: replay
        )
        delivery.update!(status: "processing", current_attempt_id: attempt.id,
          last_attempt_started_at: now, attempts_count: attempt.attempt_number,
          automatic_attempts_count: delivery.automatic_attempts_count + (replay ? 0 : 1),
          work_due_at: nil, processing_expires_at: now + (recoverable ? 90 : 30),
          recovery_eligible_at: recoverable ? now + 30 : nil)
        replay&.update!(execution_status: "processing")
        attempt
      end
    end

    def authorize(attempt)
      with_target do |delivery, application, endpoint, now|
        next unless current?(delivery, attempt, now)
        next if attempt.reload.send_authorized_at

        reason = blocked_reason(delivery, application, endpoint)
        secret = endpoint&.usable_signing_secret unless reason
        if reason || !secret
          AttemptFinalizer.fail_attempt!(delivery, attempt, now, reason || "secret_needs_rotation")
          next
        end

        signed = Signer.prepare(event: delivery.event, delivery_id: delivery.id,
          attempt_number: attempt.attempt_number, secret: secret, timestamp: now.to_i)
        attempt.update!(send_authorized_at: now)
        signed
      end
    end

    def before_send_failure(attempt)
      with_target do |delivery, application, endpoint, now|
        next "interrupted" unless current?(delivery, attempt, now) && attempt.reload.send_authorized_at

        blocked_reason(delivery, application, endpoint) || :allowed
      end.then { |reason| reason == :allowed ? false : (reason || "interrupted") }
    end

    private

    def with_target
      endpoint_id = Delivery.where(id: @delivery_id, application_id: @application_id).pick(:webhook_endpoint_id)
      return unless endpoint_id

      Delivery.transaction do
        application = Application.lock.find(@application_id)
        endpoint = application.webhook_endpoints.lock.find_by(id: endpoint_id)
        delivery = application.deliveries.lock.find_by(id: @delivery_id)
        yield delivery, application, endpoint, Delivery.database_time if delivery
      end
    end

    def current?(delivery, attempt, now)
      delivery.status == "processing" && delivery.work_generation == @generation &&
        delivery.current_attempt_id == attempt.id && now < delivery.processing_expires_at
    end

    def blocked_reason(delivery, application, endpoint)
      return "endpoint_inactive" unless endpoint
      return if delivery.work_kind == "initial"
      return "endpoint_inactive" if application.archived? || endpoint.status != "active"

      replay = delivery.current_replay_item
      url = replay&.destination_url || delivery.destination_url
      revision = replay&.expected_endpoint_revision || delivery.original_destination_revision
      "destination_changed" unless endpoint.destination_url == url && endpoint.destination_revision == revision
    end
  end
end
