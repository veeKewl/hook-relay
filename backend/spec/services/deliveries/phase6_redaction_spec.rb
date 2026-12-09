require "rails_helper"

RSpec.describe "Phase 6 delivery history redaction" do
  it "returns controlled diagnostics and never serializes receiver content, full URLs, or arbitrary failures" do
    delivery = create(:delivery, destination_url: "https://example.com/path?key=private-fixture",
      last_failure_reason: "private-fixture")
    attempt = create(:delivery_attempt, :failed, delivery: delivery, error_category: "private-fixture",
      response_excerpt: "private-fixture")

    fields = [
      Deliveries::HistoryQuery.summary(delivery),
      Deliveries::HistoryQuery.attempt(attempt)
    ].to_json
    expect(fields).to include("https://example.com", "permanent_failure")
    expect(fields).not_to include("private-fixture", "response_excerpt", "destination_url")
  end

  it "logs structured ownership and safe diagnostics without the destination or raw error" do
    delivery = create(:delivery, destination_url: "https://example.com/path?token=private-fixture")
    expect(Rails.logger).to receive(:info) do |message|
      expect(JSON.parse(message)).to include(
        "workspace_id" => delivery.application.workspace_id, "delivery_id" => delivery.id,
        "origin" => "automatic_retry", "error_category" => "permanent_failure"
      )
      expect(message).not_to include("private-fixture", "example.com")
    end

    Deliveries::Dispatcher.log(delivery, outcome: "failed", error_category: "private-fixture",
      origin: "automatic_retry")
  end
end
