require "rails_helper"

RSpec.describe "Phase 6 delivery history", type: :request do
  it "returns a summary without attempts and scopes attempt inspection to the workspace" do
    delivery = create(:delivery, :failed, last_failure_reason: "attempts_exhausted")
    attempt = create(:delivery_attempt, :failed, delivery: delivery, origin: "automatic_retry")
    root = "/api/v3/deliveries/#{delivery.id}"
    headers = workspace_auth_headers(delivery.application.workspace)

    get root, headers: headers
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.fetch("data")).to include("status" => "failed", "attempts_count" => 1)
    expect(response.parsed_body.fetch("data")).not_to have_key("attempts")
    get "#{root}/attempts/#{attempt.id}", headers: headers
    expect(response.parsed_body.fetch("data")).to include("origin" => "automatic_retry", "http_status" => 500)
    get "#{root}/attempts/#{attempt.id}", headers: workspace_auth_headers(create(:workspace))
    expect(response).to have_http_status(:not_found)
  end
end

RSpec.describe "Phase 6 cursor contract", type: :request do
  it "keeps tied rows distinct between pages and rejects reuse with another scope" do
    application = create(:application)
    time = Time.utc(2026, 12, 8)
    rows = Array.new(3) do
      create(:delivery, event: create(:event, application: application), created_at: time)
    end
    headers = workspace_auth_headers(application.workspace)

    get "/api/v3/deliveries", params: { limit: 2 }, headers: headers
    page = response.parsed_body
    cursor = page.dig("meta", "next_cursor")
    get "/api/v3/deliveries", params: { limit: 2, cursor: cursor }, headers: headers
    ids = page.fetch("data").pluck("id") + response.parsed_body.fetch("data").pluck("id")
    expect(ids).to eq(rows.map(&:id).sort.reverse)

    get "/api/v3/deliveries", params: { limit: 2, cursor: cursor, application_id: application.id }, headers: headers
    expect(response).to have_http_status(:unprocessable_content)
  end
end
