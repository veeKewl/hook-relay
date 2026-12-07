require "rails_helper"

RSpec.describe Delivery, type: :model do
  let(:application) { create(:application) }
  let(:endpoint) { create(:webhook_endpoint, application: application) }
  let(:event) { create(:event, application: application) }

  def build_delivery(**attrs)
    Delivery.create!(
      event: event, webhook_endpoint: endpoint, application: application,
      destination_url: endpoint.destination_url, **attrs
    )
  end

  it "enforces a unique (event_id, webhook_endpoint_id) pair at the DB level" do
    build_delivery
    duplicate = Delivery.new(event: event, webhook_endpoint: endpoint, application: application, destination_url: endpoint.destination_url)

    expect { duplicate.save!(validate: false) }.to raise_error(ActiveRecord::RecordNotUnique)
  end

  describe ".claim" do
    it "transitions pending -> processing, sets current_attempt_id, increments attempts_count, creates attempt 1" do
      delivery = build_delivery

      attempt_id = Delivery.claim(delivery.id)
      delivery.reload

      expect(attempt_id).to be_present
      expect(delivery.status).to eq("processing")
      expect(delivery.current_attempt_id).to eq(attempt_id)
      expect(delivery.attempts_count).to eq(1)
      expect(delivery.attempts.sole.attempt_number).to eq(1)
    end

    it "is a no-op on a still-fresh processing row (no second claim, no new attempt)" do
      delivery = build_delivery
      Delivery.claim(delivery.id)

      result = Delivery.claim(delivery.id)

      expect(result).to be_nil
      expect(delivery.reload.attempts.count).to eq(1)
    end

    it "re-claims a stale processing row with attempts_count 1, closing the dangling attempt as interrupted" do
      delivery = build_delivery(status: "processing", attempts_count: 1,
                                 last_attempt_started_at: 1.hour.ago, current_attempt_id: SecureRandom.uuid)
      DeliveryAttempt.create!(delivery: delivery, attempt_number: 1, destination_url: delivery.destination_url, started_at: 1.hour.ago)

      attempt_id = Delivery.claim(delivery.id)
      delivery.reload

      expect(attempt_id).to be_present
      expect(delivery.attempts_count).to eq(2)
      expect(delivery.attempts.find_by(attempt_number: 1).outcome).to eq("failed")
      expect(delivery.attempts.find_by(attempt_number: 1).error_category).to eq("interrupted")
      expect(delivery.attempts.find_by(attempt_number: 2)).to be_present
    end

    it "never gives a third attempt to a stale row already at attempts_count 2" do
      delivery = build_delivery(status: "processing", attempts_count: 2, last_attempt_started_at: 1.hour.ago)

      expect(Delivery.claim(delivery.id)).to be_nil
      expect(delivery.reload.attempts_count).to eq(2)
    end
  end

  describe ".force_fail_if_exhausted" do
    it "marks a stale, exhausted processing delivery failed and closes its open attempt" do
      delivery = build_delivery(status: "processing", attempts_count: 2,
                                 last_attempt_started_at: 1.hour.ago, current_attempt_id: SecureRandom.uuid)
      DeliveryAttempt.create!(delivery: delivery, attempt_number: 2, destination_url: delivery.destination_url, started_at: 1.hour.ago)

      Delivery.force_fail_if_exhausted(delivery.id)
      delivery.reload

      expect(delivery.status).to eq("failed")
      expect(delivery.attempts.find_by(attempt_number: 2).error_category).to eq("interrupted")
    end

    it "is a no-op when the delivery no longer matches (already resolved, or not actually stale/exhausted)" do
      delivery = build_delivery(status: "delivered", attempts_count: 2, last_attempt_started_at: 1.hour.ago)

      expect { Delivery.force_fail_if_exhausted(delivery.id) }.not_to change { delivery.reload.status }
    end
  end

  describe "terminal-status safety (no reversal race)" do
    it "never lets a late real completion overwrite a delivery already force-failed" do
      delivery = build_delivery(status: "processing", attempts_count: 2,
                                 last_attempt_started_at: 1.hour.ago, current_attempt_id: SecureRandom.uuid)
      attempt = DeliveryAttempt.create!(delivery: delivery, attempt_number: 2, destination_url: delivery.destination_url, started_at: 1.hour.ago)

      Delivery.force_fail_if_exhausted(delivery.id)
      # The "real" worker, unaware it was already force-failed, now tries to complete normally.
      Delivery.complete_attempt(delivery_id: delivery.id, attempt_id: attempt.id, outcome: "delivered", http_status: 200)

      expect(delivery.reload.status).to eq("failed")
    end
  end
end
