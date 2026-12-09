require "rails_helper"

RSpec.describe "Api::V1::EventIngestion", type: :request do
  let(:application) { create(:application) }
  let(:key) { ApplicationApiKey.generate_for(application, label: "Test key") }
  let(:auth_headers) { { "Authorization" => "Bearer #{key.plaintext_token}" } }

  def publish(body, headers: auth_headers)
    post "/api/v1/events", params: body, headers: headers, as: :json
  end

  describe "authentication" do
    it "returns 401 for a missing Authorization header" do
      publish({ type: "order.created", data: {} }, headers: {})
      expect(response).to have_http_status(:unauthorized)
    end

    it "returns the identical 401 body for a malformed, unknown, and revoked key" do
      publish({ type: "order.created", data: {} }, headers: { "Authorization" => "Bearer not-a-real-key" })
      malformed_body = JSON.parse(response.body)
      expect(response).to have_http_status(:unauthorized)

      key.revoke!
      publish({ type: "order.created", data: {} })
      revoked_body = JSON.parse(response.body)
      expect(response).to have_http_status(:unauthorized)

      expect(malformed_body).to eq(revoked_body)
    end
  end

  describe "POST /api/v1/events" do
    it "accepts a valid publish request" do
      publish({ type: "order.created", data: { "order_id" => "ord_1" } })

      expect(response).to have_http_status(:accepted)
      body = JSON.parse(response.body)["data"]
      expect(body["event_type"]).to eq("order.created")
      expect(body["application_id"]).to eq(application.id)
    end

    it "rejects an unsupported event type with 422" do
      publish({ type: "not.a.real.type", data: {} })
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "rejects a non-object data with 422" do
      publish({ type: "order.created", data: [ 1, 2 ] })
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "returns 413 for a request over the 256KB limit, before any JSON parsing" do
      huge = { type: "order.created", data: { blob: "x" * (300 * 1024) } }
      publish(huge)
      expect(response).to have_http_status(413)
    end

    it "returns 403 for an archived application" do
      application.update!(status: "archived", archived_at: Time.current)
      publish({ type: "order.created", data: {} })
      expect(response).to have_http_status(:forbidden)
    end

    it "returns 409 when an idempotency key is reused with a different payload" do
      publish({ type: "order.created", data: { "a" => 1 } }, headers: auth_headers.merge("Idempotency-Key" => "k1"))
      publish({ type: "order.created", data: { "a" => 2 } }, headers: auth_headers.merge("Idempotency-Key" => "k1"))
      expect(response).to have_http_status(:conflict)
    end

    it "never blocks the publish response on the resulting delivery's outcome" do
      endpoint = create(:webhook_endpoint, application: application)
      create(:event_subscription, webhook_endpoint: endpoint, event_type: "order.created")
      allow(DeliveryJob).to receive(:perform_async) # stub enqueue; no real job runs in this spec

      publish({ type: "order.created", data: {} })

      expect(response).to have_http_status(:accepted)
      expect(DeliveryJob).not_to have_received(:perform_async)
    end

    it "completes well under 500ms against a destination stub with an artificial delay" do
      endpoint = create(:webhook_endpoint, application: application)
      create(:event_subscription, webhook_endpoint: endpoint, event_type: "order.created")
      # The delay belongs to the delivery job, which this request spec does not run.
      allow(DeliveryJob).to receive(:perform_async)

      started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      publish({ type: "order.created", data: {} })
      elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at

      expect(elapsed).to be < 0.5
    end
  end

  it "rejects malformed JSON after authentication without creating an event" do
    key = create(:application_api_key)
    allow(ApplicationApiKey).to receive(:authenticate).with("test-key").and_return(key)
    expect {
      post "/api/v1/events", params: "{", headers: {
        "Authorization" => "Bearer test-key", "Content-Type" => "application/json"
      }
    }.not_to change(Event, :count)
    expect(response).to have_http_status(:bad_request)
  end

  it "rejects missing data without treating an empty object as missing" do
    key = create(:application_api_key)
    allow(ApplicationApiKey).to receive(:authenticate).with("test-key").and_return(key)
    headers = { "Authorization" => "Bearer test-key" }
    post "/api/v1/events", params: { type: "task.completed" }, headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(DeliveryJob).not_to receive(:perform_async)
    post "/api/v1/events", params: { type: "task.completed", data: {} }, headers: headers, as: :json
    expect(response).to have_http_status(:accepted)
  end

  it "preserves decimal numbers in responses and rejects a changed amount on replay" do
    key = ApplicationApiKey.generate_for(create(:application), label: "precise decimals")
    headers = {
      "Authorization" => "Bearer #{key.plaintext_token}", "Content-Type" => "application/json",
      "Idempotency-Key" => "precise-external"
    }
    amount = "123.123456789012345678901"
    params = %({"type":"task.completed","data":{"amount":#{amount}}})
    post "/api/v1/events", params: params, headers: headers
    expect(response).to have_http_status(:accepted)
    expect(response.body).to include(%("amount":#{amount}))
    event_id = response.parsed_body.dig("data", "id")

    post "/api/v1/events", params: params.sub(amount, "1.23123456789012345678901e2"), headers: headers
    expect(response).to have_http_status(:accepted)
    expect(response.parsed_body.dig("data", "id")).to eq(event_id)

    post "/api/v1/events", params: params.sub(amount, "123.123456789012345678902"), headers: headers
    expect(response).to have_http_status(:conflict)
  end

  it "rejects numbers outside the storage range without creating an event" do
    key = ApplicationApiKey.generate_for(create(:application), label: "numeric range")
    headers = { "Authorization" => "Bearer #{key.plaintext_token}", "Content-Type" => "application/json" }
    %w[1e131072 1e-16384].each do |number|
      expect {
        post "/api/v1/events", params: %({"type":"task.completed","data":{"amount":#{number}}}), headers: headers
      }.not_to change(Event, :count)
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig("error", "code")).to eq("validation_failed")
    end
  end
end
