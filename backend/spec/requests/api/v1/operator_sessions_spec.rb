require "rails_helper"

RSpec.describe "Private operator sessions", type: :request do
  let(:operator) { create(:operator) }
  let(:workspace) { create(:workspace) }

  before { WorkspaceMembership.create!(operator:, workspace:, granted_at: Time.current) }

  it "issues a host-only secure cookie and stores only a digest" do
    sign_in_operator(operator)
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig("data", "selected_workspace_id")).to eq(workspace.id)
    expect(response.headers["Cache-Control"]).to include("no-store")
    cookie_headers = Array(response.headers["Set-Cookie"]).join("\n")
    expect(cookie_headers).to include("httponly", "secure", "samesite=strict")
    expect(cookie_headers).not_to include("domain=")
    expect(OperatorSession.sole.token_digest).not_to eq(cookies["__Host-hookrelay_session"])

    get "/api/v1/applications"
    expect(response).to have_http_status(:ok)
  end

  it "denies sign-in from a public listener even with a private Origin" do
    https!
    host! "public.example.test"
    get "/api/v1/operator/csrf", headers: { "Origin" => OperatorAuthHelper::PRIVATE_ORIGIN }
    expect(response).to have_http_status(:not_found)
  end

  it "rejects missing, mismatched and cross-origin authenticity" do
    use_private_ingress
    payload = { email: operator.normalized_email, password: operator.password }
    post "/api/v1/operator/session", params: payload, as: :json
    expect(response).to have_http_status(:forbidden)

    headers = private_mutation_headers
    post "/api/v1/operator/session", params: payload, headers: headers.merge("X-CSRF-Token" => "incorrect"),
      as: :json
    expect(response).to have_http_status(:forbidden)
    post "/api/v1/operator/session", params: payload, headers: headers.merge("Origin" => "https://other.example"),
      as: :json
    expect(response).to have_http_status(:forbidden)
    expect(OperatorSession.count).to eq(0)
  end

  it "throttles repeated bad credentials and gives generic errors" do
    5.times do
      sign_in_operator(operator, password: "wrong")
      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body.dig("error", "code")).to eq("unauthenticated")
    end

    sign_in_operator(operator)
    expect(response).to have_http_status(:too_many_requests)
    expect(response.headers["Retry-After"].to_i).to be_positive
  end

  it "rotates on workspace selection and enforces membership revocation on the next request" do
    other_workspace = create(:workspace)
    other_membership = WorkspaceMembership.create!(operator:, workspace: other_workspace, granted_at: Time.current)
    sign_in_operator(operator)
    expect(response.parsed_body.dig("data", "selected_workspace_id")).to be_nil
    get "/api/v1/applications"
    expect(response).to have_http_status(:forbidden)

    initial = OperatorSession.sole
    patch "/api/v1/operator/session/workspace", params: { workspace_id: other_workspace.id },
      headers: private_mutation_headers, as: :json
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig("data", "selected_workspace_id")).to eq(other_workspace.id)
    expect(initial.reload.revoked_at).to be_present
    expect(OperatorSession.active.sole.expires_at).to eq(initial.expires_at)

    other_membership.update!(revoked_at: Time.current)
    get "/api/v1/applications"
    expect(response).to have_http_status(:forbidden)
  end

  it "rejects revoked accounts and expired sessions and invalidates logout" do
    sign_in_operator(operator)
    delete "/api/v1/operator/session", headers: private_mutation_headers
    expect(response).to have_http_status(:no_content)
    expect(OperatorSession.active).to be_empty

    sign_in_operator(operator)
    OperatorSession.active.sole.update!(last_seen_at: 31.minutes.ago)
    get "/api/v1/operator/session"
    expect(response).to have_http_status(:unauthorized)

    sign_in_operator(operator)
    operator.update!(disabled_at: Time.current)
    get "/api/v1/operator/session"
    expect(response).to have_http_status(:unauthorized)
  end
end
