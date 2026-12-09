require "rails_helper"

RSpec.describe "Manual replay dispatch" do
  it "signs the original event with a rotated secret, records one manual failure, and schedules no retry" do
    delivery = create(:delivery, :failed, failure_generation: 1)
    workspace = delivery.application.workspace
    endpoint = delivery.webhook_endpoint
    confirmation = Deliveries::ReplayConfirmation.new(workspace)
    review = confirmation.preview([ delivery.id ])
    items = confirmation.register(review.fetch(:confirmation_id), review.fetch(:confirmation_token), [])
    receipt = Deliveries::ReplayAdmission.new(workspace).call(items).sole
    endpoint.rotate_secret!
    rotated_secret = endpoint.plaintext_secret
    expect(Deliveries::SafeRequestClient).to receive(:call).once do |**args|
      headers = args.fetch(:headers)
      expect(headers).to include("X-HookRelay-Delivery-Id" => delivery.id, "X-HookRelay-Event-Id" => delivery.event_id)
      expect(JSON.parse(args.fetch(:body)).fetch("data")).to eq(delivery.event.payload)
      expect(headers.fetch("X-HookRelay-Signature")).to eq(Deliveries::Signer.sign(secret: rotated_secret,
        timestamp: headers.fetch("X-HookRelay-Timestamp"), raw_body: args.fetch(:body)))
      expect(args[:before_send].call).to be(true)
      args[:on_close].call(Delivery.database_time)
      Deliveries::SafeRequestClient::Result.new(outcome: "failed", http_status: 503, error_category: "http_error")
    end

    delivery.reload
    DeliveryJob.new.perform(delivery.id, delivery.application_id, delivery.work_generation)

    expect(receipt.reload).to have_attributes(execution_status: "failed")
    expect(delivery.reload).to have_attributes(status: "failed", work_due_at: nil, failure_generation: 2)
    expect(delivery.attempts.sole).to have_attributes(origin: "manual_replay", http_status: 503)
  end
end
