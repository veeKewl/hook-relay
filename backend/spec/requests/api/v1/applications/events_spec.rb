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

  it "uses the route application and shares replay with the application-key route" do
    key = ApplicationApiKey.generate_for(application, label: "test")
    other_app = create(:application, workspace: other_workspace)
    payload = { type: "task.completed", data: {}, application_id: other_app.id }
    idempotency = { "Idempotency-Key" => "shared" }
    post "/api/v1/applications/#{application.id}/events",
      params: payload, headers: headers.merge(idempotency), as: :json

    expect(response).to have_http_status(:accepted)
    accepted = response.parsed_body.fetch("data")
    expect(accepted.fetch("application_id")).to eq(application.id)

    post "/api/v1/events", params: payload,
      headers: idempotency.merge("Authorization" => "Bearer #{key.plaintext_token}"), as: :json
    expect(response.parsed_body.dig("data", "id")).to eq(accepted.fetch("id"))
  end

  it "compares nearby decimal values exactly when the dashboard reuses a key" do
    path = "/api/v1/applications/#{application.id}/events"
    json_headers = headers.merge("Content-Type" => "application/json", "Idempotency-Key" => "precise-dashboard")
    amount = "0.123456789012345678901"
    payload = %({"type":"task.completed","data":{"amount":#{amount},"count":1}})
    post path, params: payload, headers: json_headers
    expect(response).to have_http_status(:accepted)
    expect(response.body).to include(%("amount":#{amount}))
    event_id = response.parsed_body.dig("data", "id")

    post path, params: %({"type":"task.completed","data":{"count":1,"amount":#{amount}}}), headers: json_headers
    expect(response).to have_http_status(:accepted)
    expect(response.parsed_body.dig("data", "id")).to eq(event_id)

    post path, params: payload.sub(amount, "0.123456789012345678902"), headers: json_headers
    expect(response).to have_http_status(:conflict)
  end
end
