require "rails_helper"

RSpec.describe "Api::V1::ApplicationApiKeys", type: :request do
  let(:workspace) { create(:workspace) }
  let(:other_workspace) { create(:workspace) }
  let(:application) { create(:application, workspace: workspace) }
  let(:headers) { workspace_auth_headers(workspace) }

  describe "POST /api/v1/applications/:application_id/api_keys" do
    it "creates a key and returns the plaintext token only in this response" do
      post "/api/v1/applications/#{application.id}/api_keys",
           params: { label: "Production server" }, headers: headers, as: :json

      expect(response).to have_http_status(:created)
      body = JSON.parse(response.body)["data"]
      expect(body["label"]).to eq("Production server")
      expect(body["api_key"]).to start_with("hr_live_")
      expect(body["display_prefix"]).to be_present
      expect(body["revoked_at"]).to be_nil
    end

    it "returns 404 for an application in a different workspace" do
      other_app = create(:application, workspace: other_workspace)

      post "/api/v1/applications/#{other_app.id}/api_keys",
           params: { label: "Production server" }, headers: headers, as: :json

      expect(response).to have_http_status(:not_found)
    end

    it "rejects a blank label" do
      post "/api/v1/applications/#{application.id}/api_keys",
           params: { label: "" }, headers: headers, as: :json

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "allows an application to hold two simultaneously active keys" do
      post "/api/v1/applications/#{application.id}/api_keys", params: { label: "A" }, headers: headers, as: :json
      token_a = JSON.parse(response.body)["data"]["api_key"]
      post "/api/v1/applications/#{application.id}/api_keys", params: { label: "B" }, headers: headers, as: :json
      token_b = JSON.parse(response.body)["data"]["api_key"]

      expect(ApplicationApiKey.authenticate(token_a)).to be_present
      expect(ApplicationApiKey.authenticate(token_b)).to be_present
    end
  end

  describe "GET /api/v1/applications/:application_id/api_keys" do
    it "never includes the plaintext token, showing label/prefix/created_at/revoked_at" do
      key = create(:application_api_key, application: application)

      get "/api/v1/applications/#{application.id}/api_keys", headers: headers

      expect(response).to have_http_status(:ok)
      body = JSON.parse(response.body)["data"]
      entry = body.find { |k| k["id"] == key.id }
      expect(entry).not_to have_key("api_key")
      expect(entry["label"]).to eq(key.label)
      expect(entry["display_prefix"]).to eq(key.display_prefix)
    end

    it "returns 404 for an application in a different workspace" do
      other_app = create(:application, workspace: other_workspace)

      get "/api/v1/applications/#{other_app.id}/api_keys", headers: headers

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "DELETE /api/v1/applications/:application_id/api_keys/:id" do
    it "revokes the key, which then no longer authenticates" do
      key = create(:application_api_key, application: application)
      token = key.plaintext_token

      delete "/api/v1/applications/#{application.id}/api_keys/#{key.id}", headers: headers

      expect(response).to have_http_status(:ok)
      expect(JSON.parse(response.body)["data"]["revoked_at"]).to be_present
      expect(ApplicationApiKey.authenticate(token)).to be_nil
    end

    it "is idempotent: revoking an already-revoked key returns 200, not an error" do
      key = create(:application_api_key, application: application)
      key.revoke!

      delete "/api/v1/applications/#{application.id}/api_keys/#{key.id}", headers: headers

      expect(response).to have_http_status(:ok)
    end

    it "returns 404 for an application in a different workspace" do
      other_app = create(:application, workspace: other_workspace)
      key = create(:application_api_key, application: other_app)

      delete "/api/v1/applications/#{other_app.id}/api_keys/#{key.id}", headers: headers

      expect(response).to have_http_status(:not_found)
    end
  end
end
