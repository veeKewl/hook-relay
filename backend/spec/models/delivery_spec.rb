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
    duplicate = Delivery.new(event: event, webhook_endpoint: endpoint, application: application,
      destination_url: endpoint.destination_url)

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
                                 last_attempt_started_at: 40.seconds.ago)
      attempt = DeliveryAttempt.create!(delivery: delivery, attempt_number: 1,
        destination_url: delivery.destination_url, started_at: 40.seconds.ago)
      delivery.update!(current_attempt_id: attempt.id)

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

  describe ".expire_processing" do
    it "marks a stale, exhausted processing delivery failed and closes its open attempt" do
      delivery = build_delivery(status: "processing", attempts_count: 2,
                                 last_attempt_started_at: 1.hour.ago)
      attempt = DeliveryAttempt.create!(delivery: delivery, attempt_number: 2,
        destination_url: delivery.destination_url, started_at: 1.hour.ago)
      delivery.update!(current_attempt_id: attempt.id)

      Delivery.expire_processing(delivery.id)
      delivery.reload

      expect(delivery.status).to eq("failed")
      expect(delivery.attempts.find_by(attempt_number: 2).error_category).to eq("interrupted")
    end

    it "is a no-op when the delivery no longer matches (already resolved, or not actually stale/exhausted)" do
      delivery = build_delivery(status: "delivered", attempts_count: 2, last_attempt_started_at: 1.hour.ago)

      expect { Delivery.expire_processing(delivery.id) }.not_to change { delivery.reload.status }
    end
  end

  describe "terminal-status safety (no reversal race)" do
    it "never lets a late real completion overwrite a delivery already force-failed" do
      delivery = build_delivery(status: "processing", attempts_count: 2,
                                 last_attempt_started_at: 1.hour.ago)
      attempt = DeliveryAttempt.create!(delivery: delivery, attempt_number: 2,
        destination_url: delivery.destination_url, started_at: 1.hour.ago)
      delivery.update!(current_attempt_id: attempt.id)

      Delivery.expire_processing(delivery.id)
      # The "real" worker, unaware it was already force-failed, now tries to complete normally.
      Delivery.complete_attempt(delivery_id: delivery.id, attempt_id: attempt.id, outcome: "delivered",
        http_status: 200)

      expect(delivery.reload.status).to eq("failed")
    end
  end

  it "rejects a destination from a different application in the database" do
    delivery = create(:delivery)
    endpoint = create(:webhook_endpoint)
    expect { delivery.update_columns(webhook_endpoint_id: endpoint.id) }
      .to raise_error(ActiveRecord::InvalidForeignKey)
  end

  it "rejects unsupported statuses and attempt counts in the database" do
    delivery = create(:delivery)
    expect { Delivery.transaction(requires_new: true) { delivery.update_columns(status: "unknown") } }
      .to raise_error(ActiveRecord::StatementInvalid, /deliveries_valid_status/)
    expect { delivery.update_columns(attempts_count: 3) }
      .to raise_error(ActiveRecord::StatementInvalid, /deliveries_valid_attempt_count/)
  end
  it "never replaces an authorized sender of unknown disposition" do
    delivery = build_delivery
    attempt_id = Delivery.claim(delivery.id)
    expect(Delivery.authorize_send(delivery.id, attempt_id)).to be true
    expect(Delivery.authorize_send(delivery.id, attempt_id)).to be false
    delivery.update_columns(last_attempt_started_at: 40.seconds.ago)
    expect(Delivery.claim(delivery.id)).to be_nil
    delivery.update_columns(last_attempt_started_at: 100.seconds.ago)
    Delivery.expire_processing(delivery.id)
    expect(Delivery.complete_attempt(delivery_id: delivery.id, attempt_id: attempt_id,
      outcome: "delivered")).to be false
    expect(delivery.reload.status).to eq("failed")
    expect(delivery.attempts.sole.error_category).to eq("interrupted")
  end

  it "allows one recovery after the original worker records confirmed transport closure" do
    delivery = build_delivery
    first = Delivery.claim(delivery.id)
    expect(Delivery.authorize_send(delivery.id, first)).to be true
    expect(Delivery.record_transport_closure(delivery.id, first)).to be true
    delivery.update_columns(last_attempt_started_at: 40.seconds.ago)

    second = Delivery.claim(delivery.id)
    expect(second).to be_present
    expect(second).not_to eq(first)
    expect(Delivery.authorize_send(delivery.id, first)).to be false
    expect(Delivery.authorize_send(delivery.id, second)).to be true
    expect(delivery.attempts.find(first).error_category).to eq("interrupted")
  end
  it "rejects a current attempt belonging to another delivery in the database" do
    first = create(:delivery)
    other_attempt_id = Delivery.claim(create(:delivery).id)

    expect { first.update_columns(current_attempt_id: other_attempt_id) }
      .to raise_error(ActiveRecord::InvalidForeignKey)
  end
end
