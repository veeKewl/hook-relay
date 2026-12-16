require "rails_helper"

RSpec.describe "Readiness", type: :request do
  it "returns only a minimal status to an in-container probe" do
    allow(Rails.env).to receive(:production?).and_return(true)
    allow(Deliveries::OperationalStatus).to receive(:database_status).and_return("migration_required")
    host! "127.0.0.1"

    get "/api/v1/readiness", env: { "REMOTE_ADDR" => "127.0.0.1" }

    expect(response).to have_http_status(:service_unavailable)
    expect(response.parsed_body).to eq("status" => "unavailable")
  end
end
