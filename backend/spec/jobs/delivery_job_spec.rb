require "rails_helper"

RSpec.describe DeliveryJob do
  before { stub_http_peer }
  let(:application) { create(:application) }
  let(:endpoint) { create(:webhook_endpoint, application: application, destination_url: "https://safe.example.com/hook") }
  let(:event) { create(:event, application: application) }
  let(:delivery) do
    Delivery.create!(event: event, webhook_endpoint: endpoint, application: application,
      destination_url: endpoint.destination_url)
  end

  before do
    resolver = instance_double(Resolv, getaddresses: [ "93.184.216.34" ])
    allow(Resolv).to receive(:new).and_return(resolver)
  end

  it "sets sidekiq_options retry: 0" do
    expect(described_class.get_sidekiq_options["retry"]).to eq(0)
  end

  it "is a no-op when the delivery cannot be claimed" do
    stub_request(:post, "https://safe.example.com/hook").to_return(status: 200)
    described_class.new.perform(delivery.id) # claims and completes it

    expect {
      described_class.new.perform(delivery.id) # already terminal -- claim returns nil
    }.not_to raise_error
    expect(a_request(:post, "https://safe.example.com/hook")).to have_been_made.once
  end

  it "completes a full claim -> dispatch -> complete cycle against a 200 response" do
    stub_request(:post, "https://safe.example.com/hook").to_return(status: 200, body: "{}")

    described_class.new.perform(delivery.id)
    delivery.reload

    expect(delivery.status).to eq("delivered")
    attempt = delivery.attempts.sole
    expect(attempt.http_status).to eq(200)
    expect(attempt.outcome).to eq("delivered")
  end

  it "logs one structured line per completed attempt with no secret/credential values" do
    stub_request(:post, "https://safe.example.com/hook").to_return(status: 200, body: "{}")
    logged = []
    allow(Rails.logger).to receive(:info) { |msg| logged << msg }

    described_class.new.perform(delivery.id)

    dispatcher_logs = logged.select { |line| line.is_a?(String) && line.include?("Deliveries::Dispatcher") }
    expect(dispatcher_logs.size).to eq(1)
    expect(dispatcher_logs.first).not_to include(endpoint.plaintext_secret)
    parsed = JSON.parse(dispatcher_logs.first)
    expect(parsed["delivery_id"]).to eq(delivery.id)
    expect(parsed["outcome"]).to eq("delivered")
  end

  it "does not replace an authorized sender that pauses immediately before writing" do
    allow(Deliveries::SafeRequestClient).to receive(:call) do |before_send:, **|
      expect(before_send.call).to be true
      delivery.update_columns(last_attempt_started_at: 91.seconds.ago)
      Delivery.expire_processing(delivery.id)
      described_class.new.perform(delivery.id)
      Deliveries::SafeRequestClient::Result.new(outcome: "delivered", http_status: 200)
    end

    described_class.new.perform(delivery.id)
    expect(Deliveries::SafeRequestClient).to have_received(:call).once
    expect(delivery.reload.status).to eq("failed")
    expect(delivery.attempts.sole.error_category).to eq("interrupted")
  end
end
