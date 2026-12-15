require "rails_helper"

RSpec.describe Events::ReceiptBackfill do
  it "records unexpired keys, preserves their timestamps, and is safe to restart" do
    now = Time.current.change(usec: 0)
    recent = create(:event, created_at: now - 40.days, idempotency_key: "recent")
    expired = create(:event, created_at: now - 90.days, idempotency_key: "old")

    expect { described_class.verify!(now:) }.to raise_error("Unexpired events are missing publish receipts")
    expect(described_class.run(now:)).to eq(1)
    expect(described_class.run(now:)).to eq(0)
    expect(described_class.verify!(now:)).to eq(1)
    receipt = PublishReceipt.find_by!(event: recent)
    expect(receipt.accepted_at).to eq(recent.created_at)
    expect(receipt.expires_at).to eq(recent.created_at + 90.days)
    expect(PublishReceipt.exists?(event: expired)).to be(false)
  end
end
