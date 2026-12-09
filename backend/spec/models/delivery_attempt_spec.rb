require "rails_helper"

RSpec.describe DeliveryAttempt, type: :model do
  let(:application) { create(:application) }
  let(:endpoint) { create(:webhook_endpoint, application: application) }
  let(:event) { create(:event, application: application) }
  let(:delivery) do
    Delivery.create!(event: event, webhook_endpoint: endpoint, application: application,
      destination_url: endpoint.destination_url)
  end

  it "makes every attempt independently retrievable, not only the most recent" do
    Delivery.claim(delivery.id)
    delivery.update_columns(status: "processing", last_attempt_started_at: 40.seconds.ago)
    Delivery.claim(delivery.id) # recovery -> attempt 2

    expect(delivery.reload.attempts.count).to eq(2)
    expect(delivery.attempts.pluck(:attempt_number)).to match_array([ 1, 2 ])
    expect(delivery.attempts.find_by(attempt_number: 1).outcome).to eq("failed")
  end

  it "enforces a unique (delivery_id, attempt_number) pair at the DB level" do
    DeliveryAttempt.create!(delivery: delivery, attempt_number: 1, destination_url: delivery.destination_url,
      started_at: Time.current)
    duplicate = DeliveryAttempt.new(delivery: delivery, attempt_number: 1, destination_url: delivery.destination_url,
      started_at: Time.current)

    expect { duplicate.save!(validate: false) }.to raise_error(ActiveRecord::RecordNotUnique)
  end

  it "preserves nullable timing on attempts without observed transport activity" do
    attempt = delivery.attempts.create!(attempt_number: 1, destination_url: delivery.destination_url,
      started_at: Time.current)
    expect(attempt.attributes.values_at("send_authorized_at", "transport_closed_at", "request_started_at"))
      .to eq([ nil, nil, nil ])
  end
end
