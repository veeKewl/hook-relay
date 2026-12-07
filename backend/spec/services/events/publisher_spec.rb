require "rails_helper"

RSpec.describe Events::Publisher, type: :model do
  let(:application) { create(:application) }

  def publish(event_type: "order.created", payload: { "a" => 1 }, idempotency_key: nil)
    described_class.call(application: application, event_type: event_type, payload: payload, idempotency_key: idempotency_key)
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
      expect(Event.count).to eq(1)

      second = publish(idempotency_key: "key-1")
      expect(second.event.id).to eq(first.event.id)
      expect(second.replay).to eq(true)
      expect(Event.count).to eq(1)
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
      result = described_class.call(application: other_application, event_type: "order.created", payload: { "a" => 1 }, idempotency_key: "shared")

      expect(result.replay).to eq(false)
    end

    it "yields exactly one Event with no raised error under a concurrent double-submit of the same key" do
      results = []
      errors = []

      threads = Array.new(2) do
        Thread.new do
          ActiveRecord::Base.connection_pool.with_connection do
            results << publish(idempotency_key: "race-key", payload: { "a" => 1 })
          rescue => e
            errors << e
          end
        end
      end
      threads.each(&:join)

      expect(errors).to be_empty
      expect(Event.where(application: application, idempotency_key: "race-key").count).to eq(1)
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

    it "creates no delivery records when the application was archived between acceptance and matching" do
      endpoint = create(:webhook_endpoint, application: application)
      create(:event_subscription, webhook_endpoint: endpoint, event_type: "order.created")

      # First #archived? call (top of #call) sees "active"; the second
      # (immediately before fan-out) sees the race: archived in between.
      call_count = 0
      allow(application).to receive(:archived?) do
        call_count += 1
        call_count > 1
      end

      result = publish
      expect(result.event).to be_persisted
      expect(Delivery.where(event: result.event)).to be_empty
    end
  end
end
