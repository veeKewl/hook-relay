require "rails_helper"

RSpec.describe Deliveries::RetryAfter do
  let(:now) { Time.utc(2026, 12, 8) }

  it "accepts one delta or HTTP date, caps it, and ignores invalid values" do
    expect(described_class.seconds([ "8" ], now)).to eq(8)
    expect(described_class.seconds([ (now + 15).httpdate ], now)).to eq(15)
    expect(described_class.seconds([ "90000000000000000000" ], now)).to eq(86400)
    [ nil, [ "-1" ], [ "8", "9" ], [ "1.2" ], [ (now - 1).httpdate ] ].each do |value|
      expect(described_class.seconds(value, now)).to be_nil
    end
  end
end
