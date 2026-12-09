require "rails_helper"

RSpec.describe "Failed deliveries dashboard", type: :request do
  it "limits failures to the workspace, date window and explicit filters" do
    workspace = create(:workspace)
    application = create(:application, workspace:)
    event = create(:event, application: application)
    failure = create(:delivery, :failed, event: event, last_terminal_failed_at: Time.current)
    create(:delivery, :failed, last_terminal_failed_at: Time.current)
    create(:delivery, event: create(:event, application: application))
    headers = workspace_auth_headers(workspace)

    get "/api/v3/failed_deliveries", params: { search: failure.id, status: "failed" }, headers: headers
    expect(response.parsed_body.fetch("data").pluck("id")).to eq([ failure.id ])

    get "/api/v3/failed_deliveries", params: { webhook_endpoint_id: create(:webhook_endpoint).id }, headers: headers
    expect(response).to have_http_status(:not_found)
  end
end
