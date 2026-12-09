require "rails_helper"

RSpec.describe "Api::V1::Applications", type: :request do
  let(:workspace) { create(:workspace) }
  let(:other_workspace) { create(:workspace) }
  let(:headers) { workspace_auth_headers(workspace) }

  describe "authentication" do
    it "returns 401 with no X-Workspace-Token header" do
      get "/api/v1/applications"

      expect(response).to have_http_status(:unauthorized)
      expect(JSON.parse(response.body)["error"]["code"]).to eq("unauthenticated")
    end

    it "returns 401 with an invalid X-Workspace-Token header" do
      get "/api/v1/applications", headers: { "X-Workspace-Token" => "not-a-real-token" }

      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe "POST /api/v1/applications" do
    it "creates an application with valid attributes" do
      post "/api/v1/applications",
           params: { name: "Storefront", description: "Primary storefront", environment: "production" },
           headers: headers, as: :json

      expect(response).to have_http_status(:created)
      body = JSON.parse(response.body)
      expect(body["data"]["name"]).to eq("Storefront")
      expect(body["data"]["status"]).to eq("active")
      expect(body["data"]["id"]).to be_present
    end

    it "rejects a duplicate name within the same workspace" do
      create(:application, workspace: workspace, name: "Storefront")

      post "/api/v1/applications", params: { name: "storefront " }, headers: headers, as: :json

      expect(response).to have_http_status(:unprocessable_content)
      body = JSON.parse(response.body)
      expect(body["error"]["code"]).to eq("validation_failed")
      expect(body["error"]["details"]).to have_key("name")
    end

    it "allows the same name across different workspaces" do
      create(:application, workspace: workspace, name: "Storefront")

      post "/api/v1/applications",
           params: { name: "Storefront" },
           headers: workspace_auth_headers(other_workspace), as: :json

      expect(response).to have_http_status(:created)
    end

    it "rejects a blank name" do
      post "/api/v1/applications", params: { name: "" }, headers: headers, as: :json

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "rejects a name over 100 characters" do
      post "/api/v1/applications", params: { name: "a" * 101 }, headers: headers, as: :json

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "allows a new application to reuse an archived application's name" do
      create(:application, :archived, workspace: workspace, name: "Storefront")

      post "/api/v1/applications", params: { name: "Storefront" }, headers: headers, as: :json

      expect(response).to have_http_status(:created)
    end
  end

  describe "GET /api/v1/applications" do
    it "returns only the caller's workspace's applications" do
      mine = create(:application, workspace: workspace, name: "Mine")
      create(:application, workspace: other_workspace, name: "Theirs")

      get "/api/v1/applications", headers: headers

      expect(response).to have_http_status(:ok)
      ids = JSON.parse(response.body)["data"].map { |a| a["id"] }
      expect(ids).to contain_exactly(mine.id)
    end

    it "defaults to active applications and excludes archived ones" do
      active = create(:application, workspace: workspace, name: "Active App")
      create(:application, :archived, workspace: workspace, name: "Archived App")

      get "/api/v1/applications", headers: headers

      ids = JSON.parse(response.body)["data"].map { |a| a["id"] }
      expect(ids).to contain_exactly(active.id)
    end

    it "filters by status=archived" do
      create(:application, workspace: workspace, name: "Active App")
      archived = create(:application, :archived, workspace: workspace, name: "Archived App")

      get "/api/v1/applications", params: { status: "archived" }, headers: headers

      ids = JSON.parse(response.body)["data"].map { |a| a["id"] }
      expect(ids).to contain_exactly(archived.id)
    end

    it "searches by partial, case-insensitive name match" do
      create(:application, workspace: workspace, name: "Storefront")
      create(:application, workspace: workspace, name: "Billing Service")

      get "/api/v1/applications", params: { q: "store" }, headers: headers

      names = JSON.parse(response.body)["data"].map { |a| a["name"] }
      expect(names).to contain_exactly("Storefront")
    end

    it "filters by environment" do
      create(:application, workspace: workspace, name: "Prod App", environment: "production")
      create(:application, workspace: workspace, name: "Dev App", environment: "development")

      get "/api/v1/applications", params: { environment: "production" }, headers: headers

      names = JSON.parse(response.body)["data"].map { |a| a["name"] }
      expect(names).to contain_exactly("Prod App")
    end

    it "paginates with a cursor, returning null next_cursor on the last page" do
      3.times { |i| create(:application, workspace: workspace, name: "App #{i}") }

      get "/api/v1/applications", params: { limit: 2 }, headers: headers
      first_page = JSON.parse(response.body)
      expect(first_page["data"].length).to eq(2)
      expect(first_page["meta"]["next_cursor"]).to be_present

      get "/api/v1/applications", params: { limit: 2, cursor: first_page["meta"]["next_cursor"] }, headers: headers
      second_page = JSON.parse(response.body)
      expect(second_page["data"].length).to eq(1)
      expect(second_page["meta"]["next_cursor"]).to be_nil
    end

    it "returns an empty list, not an error, when nothing matches" do
      get "/api/v1/applications", params: { q: "nonexistent" }, headers: headers

      expect(response).to have_http_status(:ok)
      expect(JSON.parse(response.body)["data"]).to eq([])
    end
  end

  describe "GET /api/v1/applications/:id" do
    it "returns the application's full details" do
      application = create(:application, workspace: workspace, name: "Storefront")

      get "/api/v1/applications/#{application.id}", headers: headers

      expect(response).to have_http_status(:ok)
      body = JSON.parse(response.body)["data"]
      expect(body).to include("id" => application.id, "name" => "Storefront")
    end

    it "returns 404 for a nonexistent id" do
      get "/api/v1/applications/#{SecureRandom.uuid}", headers: headers

      expect(response).to have_http_status(:not_found)
    end

    it "returns an identical 404 for an id belonging to a different workspace" do
      theirs = create(:application, workspace: other_workspace)

      get "/api/v1/applications/#{theirs.id}", headers: headers

      expect(response).to have_http_status(:not_found)
    end

    it "returns archived application data unchanged" do
      application = create(:application, :archived, workspace: workspace)

      get "/api/v1/applications/#{application.id}", headers: headers

      expect(JSON.parse(response.body)["data"]["status"]).to eq("archived")
    end
  end

  describe "PATCH /api/v1/applications/:id" do
    it "updates name, description, and environment" do
      application = create(:application, workspace: workspace, name: "Old Name")

      patch "/api/v1/applications/#{application.id}",
            params: { name: "New Name", environment: "staging" }, headers: headers, as: :json

      expect(response).to have_http_status(:ok)
      body = JSON.parse(response.body)["data"]
      expect(body["name"]).to eq("New Name")
      expect(body["environment"]).to eq("staging")
      expect(body["id"]).to eq(application.id)
    end

    it "rejects renaming to a name already used by another active application" do
      create(:application, workspace: workspace, name: "Taken")
      application = create(:application, workspace: workspace, name: "Mine")

      patch "/api/v1/applications/#{application.id}", params: { name: "Taken" }, headers: headers, as: :json

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "rejects editing an archived application" do
      application = create(:application, :archived, workspace: workspace)

      patch "/api/v1/applications/#{application.id}", params: { description: "new" }, headers: headers, as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(application.reload.description).not_to eq("new")
    end

    it "returns 404 for an application in a different workspace" do
      theirs = create(:application, workspace: other_workspace)

      patch "/api/v1/applications/#{theirs.id}", params: { name: "Hijacked" }, headers: headers, as: :json

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "POST /api/v1/applications/:id/archive" do
    it "archives an active application" do
      application = create(:application, workspace: workspace)

      post "/api/v1/applications/#{application.id}/archive", headers: headers

      expect(response).to have_http_status(:ok)
      body = JSON.parse(response.body)["data"]
      expect(body["status"]).to eq("archived")
      expect(body["archived_at"]).to be_present
    end

    it "is a non-error no-op when already archived" do
      application = create(:application, :archived, workspace: workspace)

      post "/api/v1/applications/#{application.id}/archive", headers: headers

      expect(response).to have_http_status(:ok)
      expect(JSON.parse(response.body)["error"]["code"]).to eq("already_archived")
    end

    it "returns 404 for an application in a different workspace" do
      theirs = create(:application, workspace: other_workspace)

      post "/api/v1/applications/#{theirs.id}/archive", headers: headers

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "POST /api/v1/applications/:id/restore" do
    it "restores an archived application" do
      application = create(:application, :archived, workspace: workspace)

      post "/api/v1/applications/#{application.id}/restore", headers: headers

      expect(response).to have_http_status(:ok)
      body = JSON.parse(response.body)["data"]
      expect(body["status"]).to eq("active")
      expect(body["archived_at"]).to be_nil
    end

    it "rejects restoring into a name conflict with another active application" do
      create(:application, workspace: workspace, name: "Storefront")
      archived = create(:application, :archived, workspace: workspace, name: "Storefront")

      post "/api/v1/applications/#{archived.id}/restore", headers: headers

      expect(response).to have_http_status(:unprocessable_content)
      expect(archived.reload.status).to eq("archived")
    end

    it "returns 404 for an application in a different workspace" do
      theirs = create(:application, :archived, workspace: other_workspace)

      post "/api/v1/applications/#{theirs.id}/restore", headers: headers

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "supported_event_types" do
    it "defaults to null (supports the full catalog) on create" do
      post "/api/v1/applications", params: { name: "Storefront" }, headers: headers, as: :json

      expect(JSON.parse(response.body)["data"]["supported_event_types"]).to be_nil
    end

    it "can be set to a valid subset via PATCH" do
      application = create(:application, workspace: workspace)

      patch "/api/v1/applications/#{application.id}",
            params: { supported_event_types: [ "order.created", "payment.succeeded" ] },
            headers: headers, as: :json

      expect(response).to have_http_status(:ok)
      expect(JSON.parse(response.body)["data"]["supported_event_types"]).to contain_exactly("order.created",
        "payment.succeeded")
    end

    it "can be reverted to null (full catalog) via PATCH" do
      application = create(:application, workspace: workspace, supported_event_types: [ "order.created" ])

      patch "/api/v1/applications/#{application.id}",
            params: { supported_event_types: nil }, headers: headers, as: :json

      expect(response).to have_http_status(:ok)
      expect(JSON.parse(response.body)["data"]["supported_event_types"]).to be_nil
    end

    it "rejects an entry not in the global event-type catalog" do
      application = create(:application, workspace: workspace)

      patch "/api/v1/applications/#{application.id}",
            params: { supported_event_types: [ "not.a.real.type" ] }, headers: headers, as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(JSON.parse(response.body)["error"]["details"]).to have_key("supported_event_types")
    end

    it "is editable even while the application is archived" do
      application = create(:application, :archived, workspace: workspace)

      patch "/api/v1/applications/#{application.id}",
            params: { supported_event_types: [ "order.created" ] }, headers: headers, as: :json

      expect(response).to have_http_status(:ok)
      expect(application.reload.supported_event_types).to eq([ "order.created" ])
    end
  end
end
