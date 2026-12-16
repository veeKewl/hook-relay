require "rails_helper"

RSpec.describe "Production recovery from lost notifications" do
  let(:application) { create(:application) }
  let(:endpoint) { create(:webhook_endpoint, application: application) }

  before { create(:event_subscription, webhook_endpoint: endpoint, event_type: "task.completed") }

  it "rediscovers a committed event after an ambiguous enqueue and does not start a duplicate attempt" do
    event = Events::Publisher.call(application: application, event_type: "task.completed", payload: {}).event
    delivery = event.deliveries.sole
    expect(delivery.status).to eq("pending")
    arguments = [ delivery.id, application.id, delivery.work_generation ]
    allow(DeliveryJob).to receive(:perform_async).with(*arguments).and_raise(RedisClient::CannotConnectError)
    Deliveries::Sweeper.dispatch
    expect(delivery.reload.work_due_at).to be_present
    expect(delivery.attempts).to be_empty

    allow(DeliveryJob).to receive(:perform_async).with(*arguments).and_return("recovered-job")
    delivery.update_columns(last_enqueued_at: 16.seconds.ago)
    Deliveries::Sweeper.dispatch
    expect(DeliveryJob).to have_received(:perform_async).with(*arguments).twice
    stub_request(:post, endpoint.destination_url).to_return(status: 200)
    stub_http_peer
    resolver = instance_double(Resolv, getaddresses: [ "93.184.216.34" ])
    allow(Resolv).to receive(:new).and_return(resolver)
    2.times { DeliveryJob.new.perform(*arguments) }
    expect(delivery.reload.status).to eq("delivered")
    expect(delivery.attempts.count).to eq(1)
  end
end
