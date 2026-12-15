require "rails_helper"

RSpec.describe "Production publish admission", type: :request do
  let(:application) { create(:application) }
  let(:api_key) { ApplicationApiKey.generate_for(application, label: "Publisher") }
  let(:body) { { type: "task.completed", data: { task_id: "1" } } }

  before do
    allow(AdmissionUsage).to receive(:enabled?).and_return(true)
    allow(AdmissionUsage).to receive(:limit).and_call_original
    allow(AdmissionUsage).to receive(:limit).with("APP_EVENTS_PER_MINUTE", 600).and_return(1)
  end

  def publish(key = api_key, idempotency = nil, payload = body)
    post "/api/v1/events", params: payload, as: :json,
      headers: { "Authorization" => "Bearer #{key.plaintext_token}" }.merge(
        idempotency ? { "Idempotency-Key" => idempotency } : {}
      )
  end

  it "allows the exact budget, counts no new work for an equivalent retry, and isolates scopes" do
    publish(api_key, "same")
    expect(response).to have_http_status(:accepted)
    original_id = response.parsed_body.dig("data", "id")

    expect { publish(api_key, "same") }.not_to change(Event, :count)
    expect(response.parsed_body.dig("data", "id")).to eq(original_id)
    expect { publish }.not_to change(Event, :count)
    expect(response).to have_http_status(:too_many_requests)
    expect(response.headers["Retry-After"].to_i).to be_positive

    other_key = ApplicationApiKey.generate_for(create(:application), label: "Other publisher")
    expect { publish(other_key) }.to change(Event, :count).by(1)
  end

  it "fails closed without committing work when a quota check is unavailable" do
    allow(AdmissionUsage).to receive(:debit_publish!).and_raise(ActiveRecord::ConnectionNotEstablished)
    expect { publish }.not_to change(Event, :count)
    expect(response).to have_http_status(:service_unavailable)
    expect(response.parsed_body.dig("error", "code")).to eq("admission_unavailable")
  end

  it "rolls back event and deliveries when a publish exceeds the fan-out budget" do
    allow(AdmissionUsage).to receive(:limit).with("MAX_FANOUT", 10).and_return(1)
    2.times do
      endpoint = create(:webhook_endpoint, application: application)
      create(:event_subscription, webhook_endpoint: endpoint, event_type: "task.completed")
    end

    expect { publish }.to change(Event, :count).by(0).and change(Delivery, :count).by(0)
    expect(response).to have_http_status(:too_many_requests)
  end

  it "does not debit a body larger than the ingress limit" do
    key = api_key
    expect { publish(key, nil, { type: "task.completed", data: { contents: "x" * (256 * 1024) } }) }
      .not_to change(Event, :count)
    expect(response).to have_http_status(413)
  end

  context "with a shared budget across two concurrent publishers", committed_records: true do
    self.use_transactional_tests = false

    it "commits one event and rejects the other without double charging" do
      target = application
      responses = with_database_threads(2) do
        workspace_application = Application.find(target.id)
        Events::Publisher.call(application: workspace_application, event_type: "task.completed", payload: {})
        :accepted
      rescue AdmissionUsage::Denied
        :limited
      end

      expect(responses).to contain_exactly(:accepted, :limited)
      expect(target.events.count).to eq(1)
      expect(AdmissionUsage.where(application: target).where.not(window: AdmissionUsage::STORAGE_WINDOW)
        .sum(:event_count)).to eq(1)
    ensure
      if target
        workspace = target.workspace
        AdmissionUsage.where(application: target).or(AdmissionUsage.where(workspace: workspace))
          .or(AdmissionUsage.where(scope: "installation")).delete_all
        Event.where(application: target).delete_all
        target.destroy!
        workspace.destroy!
      end
    end
  end
end
