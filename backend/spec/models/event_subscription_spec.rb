require "rails_helper"

RSpec.describe EventSubscription, type: :model do
  let(:application) { create(:application) }
  let(:webhook_endpoint) { create(:webhook_endpoint, application: application) }

  describe "validations" do
    it "is valid with a catalog event type" do
      expect(build(:event_subscription, webhook_endpoint: webhook_endpoint, event_type: "order.created")).to be_valid
    end

    it "rejects an event type outside the global catalog" do
      subscription = build(:event_subscription, webhook_endpoint: webhook_endpoint, event_type: "not.a.real.type")

      expect(subscription).not_to be_valid
      expect(subscription.errors[:event_type]).to be_present
    end

    it "rejects an event type not in the owning application's supported set" do
      application.update!(supported_event_types: [ "order.created" ])
      subscription = build(:event_subscription, webhook_endpoint: webhook_endpoint, event_type: "payment.succeeded")

      expect(subscription).not_to be_valid
    end

    it "allows an event type the application's supported set includes" do
      application.update!(supported_event_types: [ "order.created" ])
      subscription = build(:event_subscription, webhook_endpoint: webhook_endpoint, event_type: "order.created")

      expect(subscription).to be_valid
    end

    it "allows any catalog event type when the application's supported set is nil" do
      expect(application.supported_event_types).to be_nil
      subscription = build(:event_subscription, webhook_endpoint: webhook_endpoint, event_type: "subscription.updated")

      expect(subscription).to be_valid
    end

    it "enforces uniqueness of (webhook_endpoint, event_type)" do
      create(:event_subscription, webhook_endpoint: webhook_endpoint, event_type: "order.created")
      duplicate = build(:event_subscription, webhook_endpoint: webhook_endpoint, event_type: "order.created")

      expect(duplicate).not_to be_valid
    end

    it "allows the same event_type on a different endpoint" do
      create(:event_subscription, webhook_endpoint: webhook_endpoint, event_type: "order.created")
      other_endpoint = create(:webhook_endpoint, application: application)

      expect(build(:event_subscription, webhook_endpoint: other_endpoint, event_type: "order.created")).to be_valid
    end
  end
end
