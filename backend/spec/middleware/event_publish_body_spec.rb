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
end
