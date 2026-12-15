require "rails_helper"

RSpec.describe EventPublishBody do
  it "caps a stream with no declared length and removes the body from ordinary Rails parameters" do
    input = StringIO.new("x" * (EventPublishBody::MAX_BYTES + 4096))
    env = { "REQUEST_METHOD" => "POST", "PATH_INFO" => "/api/v1/events",
      "HTTP_TRANSFER_ENCODING" => "chunked", "rack.input" => input }

    described_class.new(->(scope) {
      expect(scope[EventPublishBody::OVERFLOW_KEY]).to be true
      expect(scope[EventPublishBody::BODY_KEY]).to be_nil
      expect(scope["rack.input"].read).to eq("")
      expect(scope["HTTP_TRANSFER_ENCODING"]).to be_nil
    }).call(env)

    expect(input.pos).to eq(EventPublishBody::MAX_BYTES + 1)
  end

  it "maps a production body deadline to the existing JSON error pipeline" do
    allow(AdmissionUsage).to receive(:enabled?).and_return(true)
    allow(Timeout).to receive(:timeout).with(5).and_raise(Timeout::Error)
    env = { "REQUEST_METHOD" => "POST", "PATH_INFO" => "/api/v1/events",
      "rack.input" => StringIO.new('{"type":"task.completed","data":{}}') }
    publisher = ->(scope) { Events::PublishInput.call(env: scope, key: nil) }

    expect { described_class.new(publisher).call(env) }.to raise_error(Events::PublishInput::Error) do |error|
      expect(error.status).to eq(408)
      expect(error.code).to eq(:request_timeout)
    end
  end
end
