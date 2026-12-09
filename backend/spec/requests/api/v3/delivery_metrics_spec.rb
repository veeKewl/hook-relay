require "rails_helper"

RSpec.describe "Delivery metrics", type: :request do
  it "counts each scoped delivery once and calculates weighted response time separately" do
    application = create(:application)
    delivered = create(:delivery, :delivered, event: create(:event, application: application))
    failed = create(:delivery, :failed, event: create(:event, application: application))
    create(:delivery_attempt, :failed, delivery: delivered, duration_ms: 50)
    create(:delivery_attempt, :delivered, delivery: delivered, attempt_number: 2, duration_ms: 100)
    create(:delivery_attempt, :failed, delivery: failed, duration_ms: 300)
    create(:delivery_attempt, :failed, delivery: create(:delivery, :failed), duration_ms: 700)
    headers = workspace_auth_headers(application.workspace)

    get "/api/v3/delivery_metrics", headers: headers
    expect(response.parsed_body.dig("data", "totals")).to include("total_deliveries" => 2,
      "successful_deliveries" => 1, "failed_deliveries" => 1, "success_rate_percent" => 50.0,
      "average_response_time_ms" => 150.0, "response_sample_count" => 3)
    expect(response.parsed_body.dig("data", "daily").length).to eq(14)

    get "/api/v3/delivery_metrics/endpoints", headers: headers
    expect(response.parsed_body.fetch("data").pluck("webhook_endpoint_id")).to match_array([
      delivered.webhook_endpoint_id, failed.webhook_endpoint_id ])
  end

  it "rejects a foreign explicit filter and malformed date bounds" do
    headers = workspace_auth_headers(create(:workspace))
    get "/api/v3/delivery_metrics", params: { application_id: create(:application).id }, headers: headers
    expect(response).to have_http_status(:not_found)
    get "/api/v3/delivery_metrics", params: { start_date: "2026-12-01" }, headers: headers
    expect(response).to have_http_status(:unprocessable_content)
  end
end
