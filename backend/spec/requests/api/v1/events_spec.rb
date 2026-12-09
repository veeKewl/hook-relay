require "rails_helper"

RSpec.describe "Api::V1::Events (workspace-scoped read)", type: :request do
  let(:workspace) { create(:workspace) }
  let(:other_workspace) { create(:workspace) }
  let(:application) { create(:application, workspace: workspace) }
  let(:headers) { workspace_auth_headers(workspace) }

  describe "GET /api/v1/events" do
    it "is authenticated with the workspace token, not an application API key" do
      get "/api/v1/events"
      expect(response).to have_http_status(:unauthorized)
    end

    it "lists events for the workspace's applications" do
      event = create(:event, application: application)

      get "/api/v1/events", headers: headers

      expect(response).to have_http_status(:ok)
      expect(JSON.parse(response.body)["data"].map { |e| e["id"] }).to include(event.id)
    end
  end

  describe "GET /api/v1/events/:id" do
    it "includes exact JSON text for the dashboard without changing the payload field" do
      payload = '{"nearby":[0.123456789012345678901,0.123456789012345678902],"large":9007199254740993}'
      event = create(:event, application: application, payload: JSON.parse(payload, decimal_class: JSON::Fragment))

      get "/api/v1/events/#{event.id}", headers: headers

      expect(response).to have_http_status(:ok)
      body = response.parsed_body.fetch("data")
      expect(body.fetch("payload")).to be_a(Hash)
      expect(body.fetch("payload_json")).to include("0.123456789012345678901", "0.123456789012345678902",
        "9007199254740993")
    end

    it "embeds a deliveries summary, explicitly empty when there are none" do
      event = create(:event, application: application)

      get "/api/v1/events/#{event.id}", headers: headers

      body = JSON.parse(response.body)["data"]
      expect(body["deliveries"]).to eq([])
    end

    it "returns 404 for an event in a different workspace" do
      other_app = create(:application, workspace: other_workspace)
      other_event = create(:event, application: other_app)

      get "/api/v1/events/#{other_event.id}", headers: headers
      expect(response).to have_http_status(:not_found)
    end
  end
end
