require "rails_helper"

RSpec.describe Deliveries::OperationalStatus do
  it "separates usable durable admission from dispatch without a live queue" do
    allow(described_class).to receive(:database_status).and_return("ready")
    allow(Sidekiq::ProcessSet).to receive(:new).and_raise(RedisClient::ConnectionError)

    expect(described_class.call).to match(
      admission: "ready", database: "ready", queue: { status: "unavailable" },
      delivery: { failed: 0, scheduled: 0, success_rate: nil, oldest_due_seconds: nil }
    )
  end
end
