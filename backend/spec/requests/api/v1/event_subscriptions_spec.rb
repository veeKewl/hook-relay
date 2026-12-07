require "rails_helper"

RSpec.describe "Api::V1::EventSubscriptions", type: :request do
  let(:workspace) { create(:workspace) }
  let(:other_workspace) { create(:workspace) }
  let(:application) { create(:application, workspace: workspace) }
  let(:endpoint) { create(:webhook_endpoint, application: application) }
  let(:headers) { workspace_auth_headers(workspace) }

  describe "POST /api/v1/endpoints/:endpoint_id/event_subscriptions" do
    it "adds a subscription" do
      post "/api/v1/endpoints/#{endpoint.id}/event_subscriptions",
           params: { event_type: "order.created" }, headers: headers, as: :json

      expect(response).to have_http_status(:created)
      expect(JSON.parse(response.body)["data"]["event_type"]).to eq("order.created")
    end

    it "is a non-error no-op when already subscribed" do
      create(:event_subscription, webhook_endpoint: endpoint, event_type: "order.created")

      post "/api/v1/endpoints/#{endpoint.id}/event_subscriptions",
           params: { event_type: "order.created" }, headers: headers, as: :json

      expect(response).to have_http_status(:ok)
      expect(JSON.parse(response.body)["error"]["code"]).to eq("already_subscribed")
      expect(endpoint.event_subscriptions.count).to eq(1)
    end

    it "rejects an event type unsupported by the owning application" do
      application.update!(supported_event_types: [ "order.created" ])

      post "/api/v1/endpoints/#{endpoint.id}/event_subscriptions",
           params: { event_type: "payment.succeeded" }, headers: headers, as: :json

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "returns 404 for a nonexistent endpoint_id" do
      post "/api/v1/endpoints/#{SecureRandom.uuid}/event_subscriptions",
           params: { event_type: "order.created" }, headers: headers, as: :json

      expect(response).to have_http_status(:not_found)
    end

    it "returns 404 for an endpoint belonging to a different workspace" do
      theirs_application = create(:application, workspace: other_workspace)
      theirs = create(:webhook_endpoint, application: theirs_application)

      post "/api/v1/endpoints/#{theirs.id}/event_subscriptions",
           params: { event_type: "order.created" }, headers: headers, as: :json

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "DELETE /api/v1/endpoints/:endpoint_id/event_subscriptions/:id" do
    it "removes only the specified subscription" do
      kept = create(:event_subscription, webhook_endpoint: endpoint, event_type: "order.created")
      removed = create(:event_subscription, webhook_endpoint: endpoint, event_type: "order.updated")

      delete "/api/v1/endpoints/#{endpoint.id}/event_subscriptions/#{removed.id}", headers: headers

      expect(response).to have_http_status(:ok)
      expect(endpoint.event_subscriptions.reload.pluck(:id)).to contain_exactly(kept.id)
    end

    it "returns 404 for an unknown subscription id" do
      delete "/api/v1/endpoints/#{endpoint.id}/event_subscriptions/#{SecureRandom.uuid}", headers: headers

      expect(response).to have_http_status(:not_found)
    end

    it "returns 404 for a subscription belonging to a different endpoint" do
      other_endpoint = create(:webhook_endpoint, application: application)
      subscription = create(:event_subscription, webhook_endpoint: other_endpoint, event_type: "order.created")

      delete "/api/v1/endpoints/#{endpoint.id}/event_subscriptions/#{subscription.id}", headers: headers

      expect(response).to have_http_status(:not_found)
    end
  end
end
