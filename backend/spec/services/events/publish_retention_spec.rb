require "rails_helper"

RSpec.describe Events::Publisher do
  let(:application) { create(:application) }

  before { allow(described_class).to receive(:receipt_mode).and_return("receipt") }

  def publish(payload, app: application, key: "phase7-key")
    described_class.call(application: app, event_type: "task.completed", payload: payload, idempotency_key: key)
  end

  it "retains an application-scoped receipt and compares exact nested numeric and array equivalence after purge" do
    payload = JSON.parse('{"b":[1.0,2],"a":{"decimal":1.234567890123456789}}', decimal_class: JSON::Fragment)
    original = publish(payload).event
    original.update_columns(payload: {}, payload_expired_at: Time.current)
    equivalent = JSON.parse('{"a":{"decimal":1234567890123456789e-18},"b":[1,2.0]}', decimal_class: JSON::Fragment)

    expect { expect(publish(equivalent).event.id).to eq(original.id) }.not_to change(Event, :count)
    expect { publish(equivalent.merge("b" => [ 2, 1 ])) }.to raise_error(described_class::ConflictError)
    expect(publish(payload, app: create(:application)).event.id).not_to eq(original.id)
    expect(original.reload.payload).to eq({})
  end

  it "refuses a PostgreSQL-out-of-range decimal during retained lookup" do
    publish({ "value" => 1 })
    invalid = JSON.parse('{"value":1e131072}', decimal_class: JSON::Fragment)

    expect { publish(invalid) }.to raise_error(Events::PublishInput::Error)
  end

  it "reuses a key at the 90-day cutoff while original protected delivery work survives" do
    endpoint = create(:webhook_endpoint, application: application)
    create(:event_subscription, webhook_endpoint: endpoint, event_type: "task.completed")
    original = publish({ "value" => 1 }).event

    set_delivery_clock(PublishReceipt.find_by!(event_id: original.id).expires_at)
    expect { expect(publish({ "value" => 1 }).event.id).not_to eq(original.id) }.to change(Event, :count).by(1)
    expect(original.deliveries.sole.status).to eq("pending")
    expect(original.reload.payload).to eq({ "value" => 1 })
  end
end
