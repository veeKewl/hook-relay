require "rails_helper"

RSpec.describe "Manual replay", type: :request do
  let(:failure_at) { Time.utc(2026, 12, 8) }
  let(:delivery) do
    create(:delivery, :failed, failure_generation: 1,
      first_terminal_failure_at: failure_at, last_terminal_failed_at: failure_at)
  end
  let(:headers) { workspace_auth_headers(delivery.application.workspace) }

  def preview(ids)
    post "/api/v3/delivery_replays/preview", params: { delivery_ids: ids }, headers: headers, as: :json
    response.parsed_body.fetch("data")
  end

  def submit(confirmation, acknowledgment = [])
    post "/api/v3/delivery_replays", params: confirmation.slice("confirmation_id", "confirmation_token")
      .merge(acknowledged_destination_change_ids: acknowledgment), headers: headers, as: :json
  end

  it "queues once and returns the original immutable confirmation result" do
    confirmation = preview([ delivery.id ])
    submit(confirmation)
    expect(response).to have_http_status(:accepted)
    result = response.parsed_body
    expect(delivery.reload).to have_attributes(status: "pending", work_kind: "manual_replay")
    expect(delivery.replay_items.sole.accepted_at).to be_present
    expect(result.to_json).not_to include(confirmation.fetch("confirmation_token"))
    submit(confirmation)
    expect(response.parsed_body).to eq(result)
    expect(delivery.replay_items.count).to eq(1)
  end

  it "blocks changed targets and denies a foreign selection without admitting any item" do
    confirmation = preview([ delivery.id ])
    delivery.webhook_endpoint.update!(destination_url: "https://example.com/revised")
    submit(confirmation)
    expect(response.parsed_body.dig("data", "items", 0, "refusal_reason", "code")).to eq("destination_changed")

    post "/api/v3/delivery_replays/preview", params: { delivery_ids: [ delivery.id, create(:delivery, :failed).id ] },
      headers: headers, as: :json
    expect(response).to have_http_status(:not_found)
  end
  it "rejects oversized batches before creating any receipts" do
    ids = Array.new(51) { SecureRandom.uuid }
    post "/api/v3/delivery_replays/preview", params: { delivery_ids: ids }, headers: headers, as: :json

    expect(response).to have_http_status(:unprocessable_content)
    expect(DeliveryReplayItem.count).to eq(0)
  end

  it "requires a fresh valid confirmation after a prior attempt is verified closed" do
    attempt = create(:delivery_attempt, :failed, delivery: delivery, error_category: "interrupted",
      send_authorized_at: failure_at)
    delivery.update!(unresolved_send_attempt_id: attempt.id)
    original = preview([ delivery.id ])
    submit(original)
    expect(response.parsed_body.dig("data", "items", 0, "refusal_reason", "code")).to eq("unresolved_send")

    Deliveries::AttemptFinalizer.record_closure(attempt)
    submit(original)
    expect(response.parsed_body.dig("data", "items", 0, "admission_status")).to eq("refused")
    submit(preview([ delivery.id ]))
    expect(response).to have_http_status(:accepted)
    expect(attempt.reload.error_category).to eq("interrupted")
  end
end
