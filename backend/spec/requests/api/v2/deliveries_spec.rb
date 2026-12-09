require "rails_helper"

RSpec.describe "Delivery history v2", type: :request do
  let(:delivery) { create(:delivery, destination_url: "https://example.com/hook?token=secret") }
  let(:headers) { workspace_auth_headers(delivery.application.workspace) }

  it "shows historical attempts without receiver content or destination credentials" do
    attempt_id = Delivery.claim(delivery.id)
    Delivery.complete_attempt(delivery_id: delivery.id, attempt_id: attempt_id, outcome: "delivered",
      http_status: 200, request_started_at: Time.current, response_excerpt: "sensitive receiver response")
    get "/api/v2/deliveries/#{delivery.id}", headers: headers

    expect(response).to have_http_status(:ok)
    data = response.parsed_body.fetch("data")
    expect(data).to include("destination_origin" => "https://example.com", "status" => "delivered")
    expect(data.fetch("attempts").sole).to include("http_status" => 200, "request_started_at" => be_present)
    expect(response.body).not_to include("secret", "response_excerpt", "destination_url", "sensitive receiver response")
  end

  it "scopes both collection and direct lookups to the workspace" do
    get "/api/v2/deliveries", headers: headers
    expect(response.parsed_body.fetch("data").pluck("id")).to eq([ delivery.id ])
    get "/api/v2/deliveries/#{delivery.id}", headers: workspace_auth_headers(create(:workspace))
    expect(response).to have_http_status(:not_found)
  end

  it "returns an authenticated 410 from retired v1 history routes" do
    allow(DeliveryHistory).to receive(:legacy_enabled?).and_return(false)
    get "/api/v1/deliveries/#{delivery.id}", headers: headers
    expect(response).to have_http_status(:gone)
    expect(response.parsed_body.dig("error", "code")).to eq("delivery_history_retired")
    get "/api/v1/deliveries"
    expect(response).to have_http_status(:unauthorized)
  end
  it "returns the precise invalid response category in v2" do
    attempt_id = Delivery.claim(delivery.id)
    Delivery.complete_attempt(delivery_id: delivery.id, attempt_id: attempt_id,
      outcome: "failed", error_category: "invalid_response")
    get "/api/v2/deliveries/#{delivery.id}", headers: headers
    expect(response.parsed_body.dig("data", "attempts", 0, "error_category")).to eq("invalid_response")
  end
  it "projects scheduled retries as processing and preserves the original terminal result through replay" do
    now = Time.utc(2026, 12, 8)
    delivery.update!(status: "scheduled")
    get "/api/v2/deliveries", params: { status: "processing" }, headers: headers
    expect(response.parsed_body.fetch("data").sole).to include("status" => "processing")
    get "/api/v2/deliveries", params: { status: "pending" }, headers: headers
    expect(response.parsed_body.fetch("data")).to be_empty

    create(:delivery_attempt, :failed, delivery: delivery, origin: "initial")
    create(:delivery_attempt, :delivered, delivery: delivery, origin: "manual_replay", attempt_number: 2)
    delivery.update!(status: "delivered", first_terminal_failure_at: now)

    get "/api/v2/deliveries", params: { status: "failed" }, headers: headers
    result = response.parsed_body.fetch("data").sole
    expect(result).to include("status" => "failed", "updated_at" => now.iso8601)
    expect(result.fetch("attempts").pluck("attempt_number")).to eq([ 1 ])
  end
end
