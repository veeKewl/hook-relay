require "rails_helper"

RSpec.describe Deliveries::RetryDecision do
  let(:now) { Time.utc(2026, 12, 8) }
  let(:policy) { { "enabled" => true, "max_attempts" => 3, "initial_delay_seconds" => 10, "max_delay_seconds" => 60 } }

  def decide(status: nil, error: nil, wait: nil, transient: false, attempts: 1, selected_policy: policy)
    result = Deliveries::SafeRequestClient::Result.new(
      outcome: "failed", http_status: status, error_category: error, retry_after_seconds: wait,
      transient: transient
    )
    described_class.call(result:, policy: selected_policy, attempts:, observed_at: now,
      random: instance_double(Random, rand: attempts == 1 ? 5 : 10))
  end

  it "classifies received status codes and temporary transport failures" do
    [ 408, 429, 500, 503, 599 ].each { |code| expect(decide(status: code).due_at).to eq(now + 5) }
    [ 200, 302, 400, 401, 404 ].each { |code| expect(decide(status: code).due_at).to be_nil }
    expect(decide(error: "timeout", transient: true).due_at).to eq(now + 5)
    expect(decide(error: "dns_failure").due_at).to be_nil
  end

  it "honors a capped receiver delay and stops at the policy limit" do
    expect(decide(status: 503, wait: 120).due_at).to eq(now + 60)
    expect(decide(status: 429, attempts: 2).due_at).to eq(now + 10)
    expect(decide(status: 500, attempts: 3).reason).to eq("attempts_exhausted")
    expect(decide(status: 500, selected_policy: policy.merge("enabled" => false)).reason).to eq("retries_disabled")
  end
end
