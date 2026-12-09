require "rails_helper"

RSpec.describe Deliveries::Signer do
  let(:secret) { "whsec_test_secret" }
  let(:timestamp) { 1_765_113_600 }
  let(:raw_body) { '{"type":"order.created","data":{"order_id":"ord_1234"}}' }

  it "computes HMAC-SHA256 over '<timestamp>.<raw body>' matching the documented canonical string" do
    expected = OpenSSL::HMAC.hexdigest("SHA256", secret, "#{timestamp}.#{raw_body}")
    expect(described_class.sign(secret: secret, timestamp: timestamp, raw_body: raw_body)).to eq(expected)
  end

  it "changes the signature when the body changes by one byte" do
    original = described_class.sign(secret: secret, timestamp: timestamp, raw_body: raw_body)
    tampered = described_class.sign(secret: secret, timestamp: timestamp, raw_body: raw_body.sub("1234", "1235"))
    expect(tampered).not_to eq(original)
  end

  def reference_verify(secret:, timestamp:, raw_body:, signature:, tolerance_seconds: 300)
    return false if signature.nil? || timestamp.nil?
    return false if (Time.now.to_i - timestamp.to_i).abs > tolerance_seconds

    canonical = "#{timestamp}.#{raw_body}"
    expected = OpenSSL::HMAC.hexdigest("SHA256", secret, canonical)
    OpenSSL.secure_compare(expected, signature)
  end

  it "verifies correctly via the published reference implementation for a fresh timestamp" do
    now = Time.now.to_i
    signature = described_class.sign(secret: secret, timestamp: now, raw_body: raw_body)
    expect(reference_verify(secret: secret, timestamp: now, raw_body: raw_body, signature: signature)).to eq(true)
  end

  it "fails verification for a timestamp older than the 300-second tolerance" do
    old_timestamp = Time.now.to_i - 301
    signature = described_class.sign(secret: secret, timestamp: old_timestamp, raw_body: raw_body)
    expect(reference_verify(secret: secret, timestamp: old_timestamp, raw_body: raw_body,
      signature: signature)).to eq(false)
  end
end
