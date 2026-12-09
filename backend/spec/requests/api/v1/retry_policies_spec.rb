require "rails_helper"

RSpec.describe "Retry policy settings", type: :request do
  let(:application) { create(:application) }
  let(:endpoint) { create(:webhook_endpoint, application: application) }
  let(:headers) { workspace_auth_headers(application.workspace) }
  let(:policy) { { enabled: true, max_attempts: 3, initial_delay_seconds: 12, max_delay_seconds: 80 } }
  let(:app_path) { "/api/v1/applications/#{application.id}/retry_policy" }
  let(:endpoint_path) { "/api/v1/endpoints/#{endpoint.id}/retry_policy" }

  it "replaces defaults, exposes the effective override, and restores inheritance" do
    put app_path, params: { policy: policy }, headers:, as: :json
    expect(response).to have_http_status(:ok)
    get endpoint_path, headers: headers
    expect(response.parsed_body.fetch("data")).to include("source" => "application",
      "effective_policy" => policy.stringify_keys)
    put endpoint_path, params: { override: policy.merge(enabled: false) }, headers:, as: :json
    expect(response.parsed_body.dig("data", "source")).to eq("endpoint")
    put endpoint_path, params: { override: nil }, headers:, as: :json
    expect(response.parsed_body.dig("data", "source")).to eq("application")
  end

  it "rejects invalid or inaccessible writes without changing the saved policy" do
    put app_path, params: { policy: policy.merge(max_attempts: 11) }, headers:, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    put app_path, params: { policy: }, headers: workspace_auth_headers(create(:workspace)), as: :json
    expect(response).to have_http_status(:not_found)
    expect(application.reload.max_attempts).to eq(5)
  end
end
