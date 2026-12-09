require "rails_helper"

RSpec.describe Events::Publisher, type: :model do
  let(:application) { create(:application) }

  def publish(event_type: "order.created", payload: { "a" => 1 }, idempotency_key: nil)
    described_class.call(application: application, event_type: event_type, payload: payload,
      idempotency_key: idempotency_key)
  end

  describe "basic publishing" do
    it "accepts valid input and persists an Event" do
      result = publish
      expect(result.event).to be_persisted
      expect(result.replay).to eq(false)
    end

    it "rejects an event type not in the catalog or not supported by the application" do
      application.update!(supported_event_types: [ "order.created" ])
      expect { publish(event_type: "payment.succeeded") }.to raise_error(ActiveRecord::RecordInvalid)
    end

    it "rejects a non-object data/missing data" do
      expect { publish(payload: [ 1 ]) }.to raise_error(ActiveRecord::RecordInvalid)
    end

    it "rejects publication for an archived application" do
      application.update!(status: "archived", archived_at: Time.current)
      expect { publish }.to raise_error(Events::Publisher::ArchivedApplicationError)
    end
  end

  describe "idempotency" do
    it "returns the original event for a repeated key with the same type/payload, creating nothing new" do
      first = publish(idempotency_key: "key-1")
      expect(application.events.count).to eq(1)

      second = publish(idempotency_key: "key-1")
      expect(second.event.id).to eq(first.event.id)
      expect(second.replay).to eq(true)
      expect(application.events.count).to eq(1)
    end

    it "raises a conflict for a repeated key with a different type or payload" do
      publish(idempotency_key: "key-1", payload: { "a" => 1 })

      expect {
        publish(idempotency_key: "key-1", payload: { "a" => 2 })
      }.to raise_error(Events::Publisher::ConflictError)
    end

    it "treats two different applications' reuse of the same key value independently" do
      other_application = create(:application)

      publish(idempotency_key: "shared")
      result = described_class.call(application: other_application, event_type: "order.created", payload: { "a" => 1 },
        idempotency_key: "shared")

      expect(result.replay).to eq(false)
    end

    context "with committed application records", :committed_records do
      self.use_transactional_tests = false

      let(:workspace) { create(:workspace) }
      let(:application) { create(:application, workspace: workspace) }

      after do
        Delivery.where(application_id: application.id).delete_all
        Event.where(application_id: application.id).delete_all
        application.webhook_endpoints.destroy_all
        application.destroy!
        workspace.destroy!
      end

      it "returns a single event and delivery under ten concurrent equivalent submissions" do
        endpoint = create(:webhook_endpoint, application: application)
        create(:event_subscription, webhook_endpoint: endpoint, event_type: "order.created")
        application_id = application.id

        results = with_database_threads(10) do
          described_class.call(application: Application.find(application_id), event_type: "order.created",
            payload: { "a" => 1 }, idempotency_key: "race-key")
        end

        expect(results.map { |result| result.event.id }.uniq.length).to eq(1)
        expect(results.count(&:replay)).to eq(9)
        expect(Delivery.where(application_id: application_id).count).to eq(1)
      end
    end

    it "replays an equivalent event after supported types change, preserving array order" do
      first = publish(idempotency_key: "equivalent", payload: { "a" => 1, "b" => [ 1, 2 ] })
      application.update!(supported_event_types: [ "order.updated" ])
      expect(publish(idempotency_key: "equivalent", payload: { "b" => [ 1, 2 ], "a" => 1 }).event).to eq(first.event)
      expect { publish(idempotency_key: "equivalent", payload: { "a" => 1, "b" => [ 2, 1 ] }) }
        .to raise_error(Events::Publisher::ConflictError)
    end

    it "still returns 202-equivalent acceptance when the subsequent enqueue is stubbed to raise" do
      allow(DeliveryJob).to receive(:perform_async).and_raise(RuntimeError, "redis unreachable")
      endpoint = create(:webhook_endpoint, application: application)
      create(:event_subscription, webhook_endpoint: endpoint, event_type: "order.created")

      result = publish
      expect(result.event).to be_persisted
      expect(Delivery.find_by(event: result.event).status).to eq("pending")
    end
  end

  describe "subscription matching & delivery-record creation" do
    it "creates exactly one delivery per eligible endpoint, excluding disabled/mismatched ones" do
      matching_1 = create(:webhook_endpoint, application: application)
      matching_2 = create(:webhook_endpoint, application: application)
      matching_3 = create(:webhook_endpoint, application: application)
      disabled = create(:webhook_endpoint, :disabled, application: application)
      wrong_type = create(:webhook_endpoint, application: application)

      [ matching_1, matching_2, matching_3, disabled ].each do |ep|
        create(:event_subscription, webhook_endpoint: ep, event_type: "order.created")
      end
      create(:event_subscription, webhook_endpoint: wrong_type, event_type: "order.updated")

      result = publish
      deliveries = Delivery.where(event: result.event)

      expect(deliveries.count).to eq(3)
      expect(deliveries.pluck(:webhook_endpoint_id)).to match_array([ matching_1.id, matching_2.id, matching_3.id ])
    end

    it "never matches an endpoint belonging to a different application" do
      other_application = create(:application)
      other_endpoint = create(:webhook_endpoint, application: other_application)
      create(:event_subscription, webhook_endpoint: other_endpoint, event_type: "order.created")

      result = publish
      expect(Delivery.where(event: result.event)).to be_empty
    end

    it "accepts and persists the event even with zero eligible endpoints, not as an error" do
      result = publish
      expect(result.event).to be_persisted
      expect(Delivery.where(event: result.event)).to be_empty
    end

    it "captures the endpoint's destination_url at that moment" do
      endpoint = create(:webhook_endpoint, application: application, destination_url: "https://example.com/hooks/a")
      create(:event_subscription, webhook_endpoint: endpoint, event_type: "order.created")

      result = publish
      delivery = Delivery.find_by(event: result.event, webhook_endpoint: endpoint)
      expect(delivery.destination_url).to eq("https://example.com/hooks/a")
    end

    it "creates at most one delivery per (event, endpoint) pair even if fan-out is attempted twice" do
      endpoint = create(:webhook_endpoint, application: application)
      create(:event_subscription, webhook_endpoint: endpoint, event_type: "order.created")

      result = publish
      # Simulate a retried fan-out attempt against the same already-created event.
      Delivery.insert_all(
        [ { id: SecureRandom.uuid, event_id: result.event.id, webhook_endpoint_id: endpoint.id,
            application_id: application.id, status: "pending", destination_url: endpoint.destination_url,
            created_at: Time.current, updated_at: Time.current } ],
        unique_by: %i[event_id webhook_endpoint_id]
      )

      expect(Delivery.where(event: result.event).count).to eq(1)
    end

    it "rolls back the event if fan-out cannot complete" do
      allow(Delivery).to receive(:with_connection).and_raise(ActiveRecord::StatementInvalid, "test failure")
      expect { expect { publish }.to raise_error(ActiveRecord::StatementInvalid) }.not_to change(Event, :count)
    end
  end
  it "stores the effective policy and revision at publication and preserves them on configuration edits" do
    endpoint = create(:webhook_endpoint, application: application)
    create(:event_subscription, webhook_endpoint: endpoint, event_type: "order.created")
    application.update!(max_attempts: 4)
    earlier = publish.event.deliveries.sole
    endpoint.update!(retries_enabled: false, max_attempts: 3, initial_delay_seconds: 9, max_delay_seconds: 60)
    later = publish.event.deliveries.sole

    expect(earlier.reload.policy_snapshot).to include("enabled" => true, "max_attempts" => 4)
    expect(later.policy_snapshot).to include("enabled" => false, "max_attempts" => 3, "initial_delay_seconds" => 9)
    expect(later.original_destination_revision).to eq(endpoint.reload.destination_revision)
    expect(later).to have_attributes(work_kind: "initial", work_generation: 1)
    expect(later.work_due_at).to be_present
  end
end
