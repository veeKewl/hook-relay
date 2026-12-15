module Deliveries
  class MonitoringFixture
    def initialize(workspace, deep:)
      rehearsal = Rails.env.production? && ENV["HOOKRELAY_REHEARSAL"] == "1" &&
        workspace.name.start_with?("Phase 7 history rehearsal ")
      unless Rails.env.development? || rehearsal
        raise ArgumentError, "Monitoring fixtures require development or a disposable history rehearsal"
      end

      @workspace = workspace
      @deep = deep
      @now = Time.current.utc.beginning_of_day
    end

    def call
      label = @deep ? "Deep" : "Ordinary"
      application = @workspace.applications.create!(name: "#{label} monitoring fixture #{SecureRandom.hex(4)}",
        environment: "development", status: "active")
      @policy = RetryPolicy.read(application)
      @endpoints = Array.new(2) do |index|
        application.webhook_endpoints.create!(name: "Fixture endpoint #{index + 1}",
          destination_url: "https://example.com/monitoring-fixture-#{index + 1}")
      end
      (0...10_000).each_slice(250) { |indices| insert_batch(indices) }
      application
    end

    private

    def insert_batch(indices)
      events = []
      deliveries = []
      attempts = []
      receipts = []
      indices.each do |index|
        endpoint = @endpoints.fetch(index % 2)
        count = @deep ? (index < 100 ? 201 : 1) : 3
        created_at = @now - (index < 100 && @deep ? (10 + index % 80) : index % 90).days
        event_id, delivery_id = SecureRandom.uuid, SecureRandom.uuid
        destination = endpoint.destination_url
        status = index.even? ? "delivered" : "failed"
        final_at = created_at + (count - 1) * 901.seconds
        replay_count = @deep ? count - 1 : 0
        first_failure = if replay_count.positive?
          created_at
        elsif status == "failed"
          final_at
        end
        events << { id: event_id, application_id: endpoint.application_id, event_type: "task.completed",
          payload: { "fixture" => index }, created_at: created_at }
        deliveries << { id: delivery_id, application_id: endpoint.application_id, event_id: event_id,
          webhook_endpoint_id: endpoint.id, destination_url: destination, status: status,
          engine_version: 6, original_destination_revision: endpoint.destination_revision, policy_snapshot: @policy,
          attempts_count: count, automatic_attempts_count: count - replay_count,
          created_at: created_at, updated_at: final_at,
          failure_generation: replay_count + (status == "failed" ? 1 : 0), first_terminal_failure_at: first_failure,
          last_terminal_failed_at: status == "failed" ? final_at : first_failure,
          last_failure_reason: first_failure ? "permanent_failure" : nil }

        1.upto(count) do |number|
          observed_at = created_at + (number - 1) * 901.seconds
          success = number == count && status == "delivered"
          replay_id = if @deep && number > 1
            receipt = replay(delivery_id, endpoint, number, observed_at, success)
            receipts << receipt
            receipt.fetch(:id)
          end
          attempts << { delivery_id: delivery_id, attempt_number: number, destination_url: destination,
            origin: replay_id ? "manual_replay" : (number == 1 ? "initial" : "automatic_retry"),
            replay_item_id: replay_id, http_status: success ? 200 : 503, duration_ms: 20 + index % 250,
            outcome: success ? "delivered" : "failed", error_category: success ? nil : "http_error",
            started_at: observed_at, request_started_at: observed_at, observed_at: observed_at,
            completed_at: observed_at }
        end
      end
      Delivery.transaction do
        Event.insert_all!(events)
        Delivery.insert_all!(deliveries)
        receipts.each_slice(1500) { |rows| DeliveryReplayItem.insert_all!(rows) }
        attempts.each_slice(1500) { |rows| DeliveryAttempt.insert_all!(rows) }
      end
    end

    def replay(delivery_id, endpoint, number, observed_at, successful)
      confirmation = SecureRandom.uuid
      { id: SecureRandom.uuid, delivery_id: delivery_id, application_id: endpoint.application_id,
        workspace_id: @workspace.id,
        confirmation_id: confirmation, confirmation_digest: Digest::SHA256.hexdigest(confirmation),
        expected_failure_generation: number - 1, expected_endpoint_revision: endpoint.destination_revision,
        destination_change_acknowledged: false, destination_url: endpoint.destination_url,
        admission_status: "accepted", accepted_at: observed_at, result_at: observed_at,
        execution_status: successful ? "delivered" : "failed",
        execution_failure_reason: successful ? nil : "permanent_failure" }
    end
  end
end
