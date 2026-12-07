require "rails_helper"

RSpec.describe Deliveries::Dispatcher do
  let(:application) { create(:application) }
  let(:endpoint) { create(:webhook_endpoint, application: application, destination_url: "https://safe.example.com/hook") }
  let(:event) { create(:event, application: application) }
  let(:delivery) do
    Delivery.create!(event: event, webhook_endpoint: endpoint, application: application, destination_url: endpoint.destination_url)
  end

  before do
    resolver = instance_double(Resolv, getaddresses: [ "93.184.216.34" ])
    allow(Resolv).to receive(:new).and_return(resolver)
  end

  it "records failed/secret_needs_rotation and never sends when the endpoint has no usable secret" do
    endpoint.update_column(:signing_secret_ciphertext, nil)

    described_class.new(delivery.id).call

    delivery.reload
    expect(delivery.status).to eq("failed")
    expect(delivery.attempts.sole.error_category).to eq("secret_needs_rotation")
    expect(a_request(:any, /safe\.example\.com/)).not_to have_been_made
  end

  it "signs, sends, and records a successful delivery" do
    stub_request(:post, "https://safe.example.com/hook").to_return(status: 200, body: "{}")

    described_class.new(delivery.id).call

    delivery.reload
    expect(delivery.status).to eq("delivered")
    expect(a_request(:post, "https://safe.example.com/hook").with { |req|
      req.headers["X-Hookrelay-Event-Id"] == event.id &&
        req.headers["X-Hookrelay-Delivery-Id"] == delivery.id &&
        req.headers["X-Hookrelay-Signature-Version"] == "v1" &&
        req.headers["X-Hookrelay-Signature"].present?
    }).to have_been_made
  end

  it "is a no-op when the delivery cannot be claimed (already processed)" do
    stub_request(:post, "https://safe.example.com/hook").to_return(status: 200)
    described_class.new(delivery.id).call # first run claims and completes it

    expect { described_class.new(delivery.id).call }.not_to(change { delivery.reload.updated_at })
  end
end
