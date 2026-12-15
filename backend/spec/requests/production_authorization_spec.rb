require "rails_helper"

RSpec.describe "Production authorization", type: :request do
  let(:operator) { create(:operator) }
  let(:owned) { create(:application) }
  let(:foreign) { create(:application) }

  before do
    WorkspaceMembership.create!(operator:, workspace: owned.workspace, granted_at: Time.current)
    allow(Rails.env).to receive(:production?).and_return(true)
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("HOOKRELAY_PRIVATE_PROXY_TOKEN").and_return("fixture-private-proxy-token")
    allow(ENV).to receive(:[]).with("HOOKRELAY_PUBLIC_API_HOST").and_return("ingest.example.test")
  end

  it "denies management on the public host even with an operator cookie and forged forwarded origin" do
    sign_in_operator(operator)
    headers = private_ingress_headers.merge(
      "Cookie" => "__Host-hookrelay_session=#{cookies['__Host-hookrelay_session']}",
      "X-Forwarded-Host" => OperatorAuthHelper::PRIVATE_HOST
    )
    host! "ingest.example.test"

    [ "/api/v1/applications", "/api/v2/deliveries", "/api/v3/delivery_metrics", "/api/v4/events" ].each do |path|
      get(path, headers:)
      expect(response).to have_http_status(:not_found)
    end
  end

  it "rejects the development token and requires trusted proxy context in production" do
    use_private_ingress
    get "/api/v1/applications", headers: { "X-Workspace-Token" => owned.workspace.api_token }
    expect(response).to have_http_status(:not_found)

    get "/api/v1/applications",
      headers: private_ingress_headers.merge("X-Workspace-Token" => owned.workspace.api_token)
    expect(response).to have_http_status(:unauthorized)
  end

  it "denies foreign resource reads, nested writes, mixed replay batches, and filtered aggregates" do
    sign_in_operator(operator)
    own_delivery = create(:delivery, :failed, application: owned, event: create(:event, application: owned))
    foreign_delivery = create(:delivery, :failed, application: foreign, event: create(:event, application: foreign))
    headers = private_ingress_headers

    [ "/api/v1/applications/#{foreign.id}", "/api/v2/deliveries/#{foreign_delivery.id}",
      "/api/v3/deliveries/#{foreign_delivery.id}/attempts",
      "/api/v3/delivery_metrics?application_id=#{foreign.id}",
      "/api/v4/endpoints?application_id=#{foreign.id}", "/api/v4/events?application_id=#{foreign.id}" ].each do |path|
      get(path, headers:)
      expect(response).to have_http_status(:not_found)
    end

    delete "/api/v1/endpoints/#{foreign_delivery.webhook_endpoint_id}/event_subscriptions/#{SecureRandom.uuid}",
      headers: private_mutation_headers
    expect(response).to have_http_status(:not_found)

    expect do
      post "/api/v3/delivery_replays/preview", params: { delivery_ids: [ own_delivery.id, foreign_delivery.id ] },
        headers: private_mutation_headers, as: :json
    end.not_to change(DeliveryReplayItem, :count)
    expect(response).to have_http_status(:not_found)
  end

  it "retires filtered legacy operator lists while permitting authorized filters in their replacement version" do
    sign_in_operator(operator)
    [ "/api/v1/endpoints", "/api/v1/events", "/api/v2/deliveries" ].each do |path|
      get "#{path}?application_id=#{owned.id}", headers: private_ingress_headers
      expect(response).to have_http_status(:gone)
    end
    get "/api/v4/endpoints?application_id=#{owned.id}", headers: private_ingress_headers
    expect(response).to have_http_status(:ok)
  end

  it "audits key issuance and rotation without granting either key management access" do
    sign_in_operator(operator)
    url = "/api/v1/applications/#{owned.id}/api_keys"
    post url, params: { label: "first" }, headers: private_mutation_headers, as: :json
    expect(response).to have_http_status(:created)
    old = response.parsed_body.fetch("data")
    expect(response.headers["Cache-Control"]).to include("no-store")

    post url, params: { label: "replacement" }, headers: private_mutation_headers, as: :json
    replacement = response.parsed_body.dig("data", "api_key")
    delete "#{url}/#{old.fetch('id')}", headers: private_mutation_headers
    expect(response).to have_http_status(:ok)

    audit = AuditRecord.where(actor_id: operator.id, application_id: owned.id)
    expect(audit.pluck(:action)).to include("application_key.issue", "application_key.revoke")
    expect(audit.as_json.to_json).not_to include(old.fetch("api_key"), replacement)
    expect(ApplicationApiKey.authenticate(old.fetch("api_key"))).to be_nil
    expect(ApplicationApiKey.authenticate(replacement).application).to eq(owned)

    delete "/api/v1/operator/session", headers: private_mutation_headers
    get url, headers: private_ingress_headers.merge("Authorization" => "Bearer #{replacement}")
    expect(response).to have_http_status(:unauthorized)
  end

  it "separates operator test publishing from public machine-key publishing and scopes both" do
    sign_in_operator(operator)
    payload = { type: "task.completed", data: { action: "authorized" } }
    post "/api/v1/applications/#{foreign.id}/events", params: payload, headers: private_mutation_headers, as: :json
    expect(response).to have_http_status(:not_found)
    post "/api/v1/applications/#{owned.id}/events", params: payload, headers: private_mutation_headers, as: :json
    expect(response).to have_http_status(:accepted)

    host! "ingest.example.test"
    key = ApplicationApiKey.generate_for(owned, label: "external")
    post "/api/v1/events", params: payload.merge(application_id: foreign.id),
      headers: { "Authorization" => "Bearer #{key.plaintext_token}" }, as: :json
    expect(response).to have_http_status(:accepted)
    expect(response.parsed_body.dig("data", "application_id")).to eq(owned.id)
    expect(foreign.events).to be_empty

    key.revoke!
    post "/api/v1/events", params: payload, headers: { "Authorization" => "Bearer #{key.plaintext_token}" }, as: :json
    expect(response).to have_http_status(:unauthorized)
  end

  it "does not let a foreign application claim queued delivery work" do
    delivery = create(:delivery, :modern, application: owned, event: create(:event, application: owned))

    expect { DeliveryJob.new.perform(delivery.id, foreign.id, delivery.work_generation) }
      .not_to change(DeliveryAttempt, :count)
    expect(delivery.reload.status).to eq("pending")
  end
end
