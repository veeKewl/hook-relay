module StubHttpPeer
  def stub_http_peer
    # WebMock does not dial a socket. Model the peer of the requested numeric connection.
    allow(Net::HTTP).to receive(:new).and_wrap_original do |constructor, *args|
      http = constructor.call(*args)
      allow(http).to receive(:ipaddr) { http.instance_variable_get(:@ipaddr) }
      http
    end
  end
end

RSpec.configure do |config|
  config.include StubHttpPeer
end
