require "rails_helper"

RSpec.describe Deliveries::SafeRequestClient do
  let(:url) { "https://receiver.example.com/hook" }
  let(:resolver) { instance_double(Resolv, getaddresses: [ "93.184.216.34" ]) }

  before do
    stub_http_peer
    allow(Rails.env).to receive(:production?).and_return(true)
  end

  it "keeps production diagnostics body-free even when legacy capture is requested" do
    stub_request(:post, url).to_return(status: 503, body: "receiver-private-data",
      headers: { "Retry-After" => "2" })

    result = described_class.call(url:, headers: {}, body: "{}", resolver:, capture_excerpt: true)

    expect(result).to have_attributes(http_status: 503, retry_after_seconds: 2, response_excerpt: nil)
  end

  it "blocks private resolutions before any HTTPS connection" do
    allow(resolver).to receive(:getaddresses).and_return([ "fc00::1" ])
    expect(Net::HTTP).not_to receive(:new)

    result = described_class.call(url:, headers: {}, body: "{}", resolver:)

    expect(result).to have_attributes(outcome: "failed", error_category: "unsafe_destination")
  end
end
