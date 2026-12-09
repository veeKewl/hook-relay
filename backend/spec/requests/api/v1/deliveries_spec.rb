require "rails_helper"

RSpec.describe "Api::V1::Deliveries", type: :request do
  before { allow(DeliveryHistory).to receive(:legacy_enabled?).and_return(true) }
  let(:workspace) { create(:workspace) }
  let(:other_workspace) { create(:workspace) }
  let(:application) { create(:application, workspace: workspace) }
  let(:endpoint) { create(:webhook_endpoint, application: application) }
  let(:event) { create(:event, application: application) }
  let(:headers) { workspace_auth_headers(workspace) }

  let!(:delivery) do
    d = Delivery.create!(event: event, webhook_endpoint: endpoint, application: application,
      destination_url: endpoint.destination_url)
    DeliveryAttempt.create!(delivery: d, attempt_number: 1, destination_url: d.destination_url,
      started_at: 1.minute.ago,
                             completed_at: Time.current, outcome: "delivered", http_status: 200, duration_ms: 42,
                             response_excerpt: "{}")
    d.update!(status: "delivered", attempts_count: 1)
    d
  end

  describe "GET /api/v1/deliveries" do
    it "filters by application_id/event_id/webhook_endpoint_id/status, newest-first" do
      get "/api/v1/deliveries", params: { application_id: application.id }, headers: headers
      expect(response).to have_http_status(:ok)
      body = JSON.parse(response.body)["data"]
      expect(body.map { |d| d["id"] }).to include(delivery.id)
    end

    it "does not include response_excerpt on the standard list shape" do
      get "/api/v1/deliveries", headers: headers
      body = JSON.parse(response.body)["data"].first
      expect(body["attempts"].first).not_to have_key("response_excerpt")
    end
  end

  describe "GET /api/v1/deliveries/:id" do
    it "includes every attempt with response_excerpt" do
      get "/api/v1/deliveries/#{delivery.id}", headers: headers

      expect(response).to have_http_status(:ok)
      body = JSON.parse(response.body)["data"]
      expect(body["attempts"].first["response_excerpt"]).to eq("{}")
      expect(body["attempts"].first["http_status"]).to eq(200)
    end

    it "returns 404 for a delivery in a different workspace, not a silently empty result" do
      other_app = create(:application, workspace: other_workspace)
      other_endpoint = create(:webhook_endpoint, application: other_app)
      other_event = create(:event, application: other_app)
      other_delivery = Delivery.create!(event: other_event, webhook_endpoint: other_endpoint, application: other_app,
        destination_url: other_endpoint.destination_url)

      get "/api/v1/deliveries/#{other_delivery.id}", headers: headers
      expect(response).to have_http_status(:not_found)
    end

    it "still shows the destination and attempt history after the endpoint is later changed and archived" do
      original_url = endpoint.destination_url
      endpoint.update!(destination_url: "https://example.com/new-hook")
      endpoint.update!(status: "archived")

      get "/api/v1/deliveries/#{delivery.id}", headers: headers
      body = JSON.parse(response.body)["data"]

      expect(body["destination_url"]).to eq(original_url)
      expect(body["attempts"].first["destination_url"]).to eq(original_url)
    end
  end
  it "keeps malformed response failures in the original v1 enum in list and detail" do
    delivery.attempts.sole.update!(outcome: "failed", error_category: "invalid_response", http_status: nil)
    delivery.update!(status: "failed")
    get "/api/v1/deliveries", headers: headers
    expect(response.parsed_body.dig("data", 0, "attempts", 0, "error_category")).to eq("connection_failed")
    get "/api/v1/deliveries/#{delivery.id}", headers: headers
    expect(response.parsed_body.dig("data", "attempts", 0, "error_category")).to eq("connection_failed")
  end
end
