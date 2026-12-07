require "rails_helper"

RSpec.describe "Api::V1::Applications::Events", type: :request do
  let(:workspace) { create(:workspace) }
  let(:other_workspace) { create(:workspace) }
  let(:application) { create(:application, workspace: workspace) }
  let(:headers) { workspace_auth_headers(workspace) }

  describe "POST /api/v1/applications/:application_id/events" do
    it "publishes on the named application's behalf via workspace-token auth" do
      post "/api/v1/applications/#{application.id}/events",
           params: { type: "order.created", data: { "order_id" => "ord_1" } },
           headers: headers, as: :json

      expect(response).to have_http_status(:accepted)
      body = JSON.parse(response.body)["data"]
      expect(body["application_id"]).to eq(application.id)
    end

    it "rejects a cross-workspace application_id as not found" do
      other_app = create(:application, workspace: other_workspace)

      post "/api/v1/applications/#{other_app.id}/events",
           params: { type: "order.created", data: {} },
           headers: headers, as: :json

      expect(response).to have_http_status(:not_found)
    end

    it "calls the identical Events::Publisher service the API-key path uses" do
      expect(Events::Publisher).to receive(:call).and_call_original

      post "/api/v1/applications/#{application.id}/events",
           params: { type: "order.created", data: {} },
           headers: headers, as: :json
    end
  end
end
