require "rails_helper"

RSpec.describe "GET /api/v1/health", type: :request do
  it "returns a successful JSON response" do
    get "/api/v1/health"

    expect(response).to have_http_status(:ok)
    expect(response.content_type).to match(%r{application/json})

    body = JSON.parse(response.body)
    expect(body["status"]).to eq("ok")
    expect(body["time"]).to be_present
  end
end
