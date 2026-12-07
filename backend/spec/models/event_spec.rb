require "rails_helper"

RSpec.describe Event, type: :model do
  let(:application) { create(:application) }

  it "requires application_id, event_type, and payload" do
    event = Event.new
    expect(event).not_to be_valid
    expect(event.errors[:event_type]).to be_present
  end

  it "requires payload to be a JSON object, not an array or scalar" do
    event = Event.new(application: application, event_type: "order.created", payload: [ 1, 2 ])
    expect(event).not_to be_valid
    expect(event.errors[:payload]).to be_present
  end

  it "rejects an event type not supported by the application" do
    application.update!(supported_event_types: [ "order.created" ])
    event = Event.new(application: application, event_type: "payment.succeeded", payload: {})
    expect(event).not_to be_valid
    expect(event.errors[:event_type]).to be_present
  end

  it "is immutable once created (no updated_at column)" do
    expect(Event.column_names).not_to include("updated_at")
  end

  it "enforces a unique (application_id, idempotency_key) pair at the DB level" do
    create(:event, application: application, idempotency_key: "dup-key")
    duplicate = build(:event, application: application, idempotency_key: "dup-key")

    expect { duplicate.save!(validate: false) }.to raise_error(ActiveRecord::RecordNotUnique)
  end

  it "allows two different applications to reuse the same idempotency key" do
    other_application = create(:application)
    create(:event, application: application, idempotency_key: "shared-key")

    expect {
      create(:event, application: other_application, idempotency_key: "shared-key")
    }.not_to raise_error
  end

  it "rejects a non-object payload even when model validations are skipped" do
    event = build(:event, application: application, payload: [])
    expect { event.save!(validate: false) }.to raise_error(ActiveRecord::StatementInvalid, /events_payload_object/)
  end
end
