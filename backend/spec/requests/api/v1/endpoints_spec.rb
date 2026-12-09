require "rails_helper"

RSpec.describe "Api::V1::Endpoints", type: :request do
  let(:workspace) { create(:workspace) }
  let(:other_workspace) { create(:workspace) }
  let(:application) { create(:application, workspace: workspace) }
  let(:headers) { workspace_auth_headers(workspace) }

  describe "authentication" do
    it "returns 401 with no X-Workspace-Token header" do
      get "/api/v1/endpoints/#{SecureRandom.uuid}"

      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe "POST /api/v1/endpoints" do
    it "creates an endpoint with valid attributes, revealing the secret once" do
      post "/api/v1/endpoints",
           params: {
             application_id: application.id,
             name: "Primary Webhook",
             destination_url: "https://example.com/hooks/hookrelay",
             description: "Main receiver"
           },
           headers: headers, as: :json

      expect(response).to have_http_status(:created)
      body = JSON.parse(response.body)["data"]
      expect(body["name"]).to eq("Primary Webhook")
      expect(body["status"]).to eq("active")
      expect(body["signing_secret"]).to start_with("whsec_")
      expect(body["signing_secret_prefix"]).to be_present
      expect(body["subscribed_event_types"]).to eq([])
    end

    it "creates an endpoint with initial event subscriptions" do
      post "/api/v1/endpoints",
           params: {
             application_id: application.id,
             name: "Primary Webhook",
             destination_url: "https://example.com/hooks/hookrelay",
             event_types: [ "order.created", "order.updated" ]
           },
           headers: headers, as: :json

      expect(response).to have_http_status(:created)
      body = JSON.parse(response.body)["data"]
      expect(body["subscribed_event_types"].map { |s|
        s["event_type"] }).to contain_exactly("order.created", "order.updated")
      expect(body["subscribed_event_types"]).to all(have_key("id"))
    end

    it "rejects a blank name and creates nothing" do
      post "/api/v1/endpoints",
           params: { application_id: application.id, name: "", destination_url: "https://example.com/hook" },
           headers: headers, as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(WebhookEndpoint.count).to eq(0)
    end

    it "rejects an unsafe destination URL and creates nothing" do
      post "/api/v1/endpoints",
           params: {
             application_id: application.id, name: "Bad", destination_url: "http://169.254.169.254/latest/meta-data"
           },
           headers: headers, as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(WebhookEndpoint.count).to eq(0)
    end

    it "permits the development-allow-listed receiver address only under Rails.env.development?" do
      original = ENV["DEV_WEBHOOK_RECEIVER_HOSTS"]
      ENV["DEV_WEBHOOK_RECEIVER_HOSTS"] = "dev-webhook-receiver:4567"
      allow(Rails.env).to receive(:development?).and_return(true)

      post "/api/v1/endpoints",
           params: {
             application_id: application.id, name: "Dev Receiver", destination_url: "http://dev-webhook-receiver:4567/"
           },
           headers: headers, as: :json

      expect(response).to have_http_status(:created)
    ensure
      ENV["DEV_WEBHOOK_RECEIVER_HOSTS"] = original
    end

    it "rejects the identical development receiver address outside development" do
      original = ENV["DEV_WEBHOOK_RECEIVER_HOSTS"]
      ENV["DEV_WEBHOOK_RECEIVER_HOSTS"] = "dev-webhook-receiver:4567"
      allow(Rails.env).to receive(:development?).and_return(false)

      post "/api/v1/endpoints",
           params: {
             application_id: application.id, name: "Dev Receiver", destination_url: "http://dev-webhook-receiver:4567/"
           },
           headers: headers, as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(WebhookEndpoint.find_by(name: "Dev Receiver")).to be_nil
    ensure
      ENV["DEV_WEBHOOK_RECEIVER_HOSTS"] = original
    end

    it "rejects an event type unsupported by the owning application and creates nothing" do
      application.update!(supported_event_types: [ "order.created" ])

      post "/api/v1/endpoints",
           params: {
             application_id: application.id, name: "Test",
             destination_url: "https://example.com/hook", event_types: [ "payment.succeeded" ]
           },
           headers: headers, as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(WebhookEndpoint.count).to eq(0)
      expect(EventSubscription.count).to eq(0)
    end

    it "returns 404 when application_id does not exist" do
      post "/api/v1/endpoints",
           params: { application_id: SecureRandom.uuid, name: "Test", destination_url: "https://example.com/hook" },
           headers: headers, as: :json

      expect(response).to have_http_status(:not_found)
    end

    it "returns 404 when application_id belongs to a different workspace" do
      theirs = create(:application, workspace: other_workspace)

      post "/api/v1/endpoints",
           params: { application_id: theirs.id, name: "Test", destination_url: "https://example.com/hook" },
           headers: headers, as: :json

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "GET /api/v1/endpoints/:id" do
    it "returns the endpoint's details without the signing secret" do
      endpoint = create(:webhook_endpoint, application: application)

      get "/api/v1/endpoints/#{endpoint.id}", headers: headers

      expect(response).to have_http_status(:ok)
      body = JSON.parse(response.body)["data"]
      expect(body["id"]).to eq(endpoint.id)
      expect(body).not_to have_key("signing_secret")
      expect(body["signing_secret_prefix"]).to eq(endpoint.signing_secret_prefix)
      expect(body["needs_secret_rotation"]).to eq(false)
    end

    it "flags needs_secret_rotation on a legacy endpoint with no usable secret" do
      endpoint = create(:webhook_endpoint, application: application)
      endpoint.update_column(:signing_secret_ciphertext, nil)

      get "/api/v1/endpoints/#{endpoint.id}", headers: headers

      expect(JSON.parse(response.body)["data"]["needs_secret_rotation"]).to eq(true)
    end

    it "returns 404 for a nonexistent id" do
      get "/api/v1/endpoints/#{SecureRandom.uuid}", headers: headers

      expect(response).to have_http_status(:not_found)
    end

    it "returns an identical 404 for an endpoint in a different workspace" do
      theirs_application = create(:application, workspace: other_workspace)
      theirs = create(:webhook_endpoint, application: theirs_application)

      get "/api/v1/endpoints/#{theirs.id}", headers: headers

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "GET /api/v1/endpoints" do
    it "returns only the caller's workspace's endpoints, defaulting to active" do
      mine = create(:webhook_endpoint, application: application, name: "Mine")
      create(:webhook_endpoint, :archived, application: application, name: "Archived Mine")
      theirs_application = create(:application, workspace: other_workspace)
      create(:webhook_endpoint, application: theirs_application, name: "Theirs")

      get "/api/v1/endpoints", headers: headers

      ids = JSON.parse(response.body)["data"].map { |e| e["id"] }
      expect(ids).to contain_exactly(mine.id)
    end

    it "filters by application_id, returning an empty list for a foreign/unknown id" do
      mine = create(:webhook_endpoint, application: application)
      other_application = create(:application, workspace: workspace)
      create(:webhook_endpoint, application: other_application)

      get "/api/v1/endpoints", params: { application_id: application.id }, headers: headers
      ids = JSON.parse(response.body)["data"].map { |e| e["id"] }
      expect(ids).to contain_exactly(mine.id)

      get "/api/v1/endpoints", params: { application_id: SecureRandom.uuid }, headers: headers
      expect(response).to have_http_status(:ok)
      expect(JSON.parse(response.body)["data"]).to eq([])
    end

    it "searches by partial, case-insensitive name match" do
      create(:webhook_endpoint, application: application, name: "Primary Webhook")
      create(:webhook_endpoint, application: application, name: "Backup Relay")

      get "/api/v1/endpoints", params: { q: "primary" }, headers: headers

      names = JSON.parse(response.body)["data"].map { |e| e["name"] }
      expect(names).to contain_exactly("Primary Webhook")
    end

    it "filters by status" do
      create(:webhook_endpoint, application: application, name: "Active")
      disabled = create(:webhook_endpoint, :disabled, application: application, name: "Disabled")

      get "/api/v1/endpoints", params: { status: "disabled" }, headers: headers

      ids = JSON.parse(response.body)["data"].map { |e| e["id"] }
      expect(ids).to contain_exactly(disabled.id)
    end

    it "paginates with a cursor, returning every endpoint exactly once" do
      ids = 5.times.map { |i| create(:webhook_endpoint, application: application, name: "Endpoint #{i}").id }

      seen = []
      cursor = nil
      loop do
        get "/api/v1/endpoints", params: { limit: 2, cursor: cursor }.compact, headers: headers
        body = JSON.parse(response.body)
        seen.concat(body["data"].map { |e| e["id"] })
        cursor = body["meta"]["next_cursor"]
        break unless cursor
      end

      expect(seen).to match_array(ids)
    end
  end

  describe "PATCH /api/v1/endpoints/:id" do
    it "updates name, destination_url, and description" do
      endpoint = create(:webhook_endpoint, application: application)

      patch "/api/v1/endpoints/#{endpoint.id}",
            params: { name: "New Name", destination_url: "https://new.example.com/hook", description: "Updated" },
            headers: headers, as: :json

      expect(response).to have_http_status(:ok)
      body = JSON.parse(response.body)["data"]
      expect(body["name"]).to eq("New Name")
      expect(body["destination_url"]).to eq("https://new.example.com/hook")
    end

    %w[active disabled archived].each do |from|
      %w[active disabled archived].each do |to|
        next if from == to

        it "allows the #{from} -> #{to} status transition directly" do
          endpoint = create(:webhook_endpoint, application: application, status: from)

          patch "/api/v1/endpoints/#{endpoint.id}", params: { status: to }, headers: headers, as: :json

          expect(response).to have_http_status(:ok)
          expect(JSON.parse(response.body)["data"]["status"]).to eq(to)
        end
      end
    end

    it "allows editing while disabled or archived" do
      %w[disabled archived].each do |status|
        endpoint = create(:webhook_endpoint, application: application, status: status)

        patch "/api/v1/endpoints/#{endpoint.id}", params: { description: "Edited while #{status}" },
              headers: headers, as: :json

        expect(response).to have_http_status(:ok)
      end
    end

    it "returns 404 for an endpoint in a different workspace" do
      theirs_application = create(:application, workspace: other_workspace)
      theirs = create(:webhook_endpoint, application: theirs_application)

      patch "/api/v1/endpoints/#{theirs.id}", params: { name: "Hijacked" }, headers: headers, as: :json

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "POST /api/v1/endpoints/:id/rotate_secret" do
    it "returns a new one-time secret, different from the original" do
      post "/api/v1/endpoints",
           params: { application_id: application.id, name: "Test", destination_url: "https://example.com/hook" },
           headers: headers, as: :json
      original_secret = JSON.parse(response.body)["data"]["signing_secret"]
      endpoint_id = JSON.parse(response.body)["data"]["id"]

      post "/api/v1/endpoints/#{endpoint_id}/rotate_secret", headers: headers

      expect(response).to have_http_status(:ok)
      body = JSON.parse(response.body)["data"]
      expect(body["signing_secret"]).to be_present
      expect(body["signing_secret"]).not_to eq(original_secret)
    end

    it "works regardless of the endpoint's current status" do
      endpoint = create(:webhook_endpoint, :archived, application: application)

      post "/api/v1/endpoints/#{endpoint.id}/rotate_secret", headers: headers

      expect(response).to have_http_status(:ok)
    end

    it "returns 404 for an endpoint in a different workspace" do
      theirs_application = create(:application, workspace: other_workspace)
      theirs = create(:webhook_endpoint, application: theirs_application)

      post "/api/v1/endpoints/#{theirs.id}/rotate_secret", headers: headers

      expect(response).to have_http_status(:not_found)
    end
  end
  it "redacts destination URLs in request and SQL logs while returning the configured URL" do
    value = "https://example.com/private?custom=synthetic-sensitive-component"
    output = StringIO.new
    capture = ActiveSupport::Logger.new(output)
    [ Rails.logger, ActiveRecord::Base.logger ].uniq.each { |logger| logger.broadcast_to(capture) }

    post "/api/v1/endpoints",
      params: { application_id: application.id, name: "Sensitive destination", destination_url: value },
      headers: headers, as: :json
    expect(response).to have_http_status(:created)
    expect(response.parsed_body.dig("data", "destination_url")).to eq(value)

    id = response.parsed_body.dig("data", "id")
    revised = "#{value}-edited"
    patch "/api/v1/endpoints/#{id}",
      params: { destination_url: revised }, headers: headers, as: :json
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig("data", "destination_url")).to eq(revised)
    expect(WebhookEndpoint.find(id).inspect).not_to include("synthetic-sensitive-component")
    expect(output.string).to include("[FILTERED]")
    expect(output.string).not_to include("synthetic-sensitive-component")
  ensure
    [ Rails.logger, ActiveRecord::Base.logger ].uniq.each { |logger| logger.stop_broadcasting_to(capture) } if capture
  end
end
