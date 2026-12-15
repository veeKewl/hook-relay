require "rails_helper"

RSpec.describe "Private operational health", type: :request do
  let(:operator) { create(:operator) }
  let(:maintenance) { Operators::Maintenance.new(actor_id: "release-maintainer") }

  it "requires the current infrastructure grant on every request" do
    allow(Deliveries::OperationalStatus).to receive(:call).and_return({ admission: "ready" })
    sign_in_operator(operator)

    get "/api/v1/readiness"
    expect(response).to have_http_status(:forbidden)

    initial_session = OperatorSession.sole
    maintenance.set_operations_grant!(operator, granted: true)
    get "/api/v1/readiness"
    expect(response).to have_http_status(:ok)
    expect(initial_session.reload.revoked_at).to be_present
    expect(OperatorSession.active.sole.expires_at).to eq(initial_session.expires_at)

    maintenance.set_operations_grant!(operator, granted: false)
    get "/api/v1/readiness"
    expect(response).to have_http_status(:forbidden)
    expect(response.parsed_body).not_to have_key("data")
    expect(AuditRecord.where(target_id: operator.id).pluck(:action)).to include("operator.operations.revoke")
  end

  it "never returns detailed information without a session or on the public origin" do
    use_private_ingress
    get "/api/v1/readiness"
    expect(response).to have_http_status(:unauthorized)

    host! "ingest.example.test"
    get "/api/v1/readiness"
    expect(response).to have_http_status(:not_found)
  end
end
