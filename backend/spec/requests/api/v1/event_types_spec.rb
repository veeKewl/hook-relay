require "rails_helper"

RSpec.describe "Api::V1::EventTypes", type: :request do
  let(:workspace) { create(:workspace) }
  let(:headers) { workspace_auth_headers(workspace) }

  describe "GET /api/v1/event_types" do
    it "returns 401 with no X-Workspace-Token header" do
      get "/api/v1/event_types"

      expect(response).to have_http_status(:unauthorized)
    end

    it "returns the full event-type catalog for any valid workspace token" do
      get "/api/v1/event_types", headers: headers

      expect(response).to have_http_status(:ok)
      expect(JSON.parse(response.body)["data"]).to match_array(EventType::CATALOG)
    end

    it "returns the identical catalog regardless of which workspace asks" do
      other_workspace = create(:workspace)

      get "/api/v1/event_types", headers: workspace_auth_headers(other_workspace)

      expect(JSON.parse(response.body)["data"]).to match_array(EventType::CATALOG)
    end
  end
end
