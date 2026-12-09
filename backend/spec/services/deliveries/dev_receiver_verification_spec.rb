require "rails_helper"
require_relative "../../../../dev-webhook-receiver/signature_verification"

RSpec.describe SignatureVerification do
  it "only accepts the exact fresh v1 signed request" do
    timestamp = "1765113600"
    secret = "disposable_secret"
    body = '{"event_id":"fixture","type":"task.completed","data":{}}'
    signature = Deliveries::Signer.sign(secret: secret, timestamp: timestamp, raw_body: body)
    request = { secret: secret, timestamp: timestamp, raw_body: body, signature: signature, version: "v1",
      now: timestamp.to_i }
    expect(described_class.valid?(**request)).to be true
    expect(described_class.valid?(**request, raw_body: "#{body} ")).to be false
    expect(described_class.valid?(**request, now: timestamp.to_i + 301)).to be false
    expect(described_class.valid?(**request, version: "v2")).to be false
    expect(described_class.valid?(**request, secret: "other")).to be false
  end
end
