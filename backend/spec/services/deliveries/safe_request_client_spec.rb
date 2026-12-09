require "rails_helper"

RSpec.describe Deliveries::SafeRequestClient do
  before { stub_http_peer }
  let(:headers) { { "Content-Type" => "application/json" } }
  let(:body) { '{"type":"order.created"}' }

  def stub_resolver(addresses)
    instance_double(Resolv).tap do |resolver|
      allow(resolver).to receive(:getaddresses).and_return(addresses)
    end
  end

  def call(url, addresses: [ "93.184.216.34" ])
    described_class.call(url: url, headers: headers, body: body, resolver: stub_resolver(addresses))
  end

  describe "SSRF / destination safety" do
    %w[
      127.0.0.1
      10.0.0.5
      172.16.0.5
      192.168.1.5
      169.254.169.254
      100.64.0.1
      224.0.0.1
      ::1
    ].each do |unsafe_ip|
      it "rejects a resolved address in the denylisted range (#{unsafe_ip}) without connecting" do
        result = call("https://evil.example.com/hook", addresses: [ unsafe_ip ])

        expect(result.outcome).to eq("failed")
        expect(result.error_category).to eq("unsafe_destination")
        expect(a_request(:any, /evil\.example\.com/)).not_to have_been_made
      end
    end

    it "connects to the resolved IP via Net::HTTP#ipaddr=, not a second separate lookup" do
      stub_request(:post, "https://safe.example.com/hook").to_return(status: 200, body: "ok")
      expect_any_instance_of(Net::HTTP).to receive(:ipaddr=).with("93.184.216.34")

      call("https://safe.example.com/hook")
    end

    it "rejects a non-https destination outside the development allow-list" do
      result = call("http://safe.example.com/hook")
      expect(result.outcome).to eq("failed")
      expect(result.error_category).to eq("unsafe_destination")
    end

    it "records a 3xx response as its own outcome, never following it" do
      stub_request(:post, "https://safe.example.com/hook").to_return(status: 302,
        headers: { "Location" => "https://other.example.com/" })

      result = call("https://safe.example.com/hook")

      expect(result.outcome).to eq("failed")
      expect(result.error_category).to eq("redirect_not_followed")
      expect(result.http_status).to eq(302)
      expect(a_request(:any, /other\.example\.com/)).not_to have_been_made
    end
  end

  describe "outcome recording" do
    it "records a 2xx response as delivered with http_status and duration_ms" do
      stub_request(:post, "https://safe.example.com/hook").to_return(status: 200, body: "{}")

      result = call("https://safe.example.com/hook")

      expect(result.outcome).to eq("delivered")
      expect(result.http_status).to eq(200)
      expect(result.duration_ms).to be_a(Integer)
    end

    it "records a 4xx/5xx response as failed/http_error with the real status" do
      stub_request(:post, "https://safe.example.com/hook").to_return(status: 500, body: "boom")

      result = call("https://safe.example.com/hook")

      expect(result.outcome).to eq("failed")
      expect(result.error_category).to eq("http_error")
      expect(result.http_status).to eq(500)
    end

    it "records a connection failure as failed/connection_failed with no fabricated http_status" do
      stub_request(:post, "https://safe.example.com/hook").to_raise(Errno::ECONNREFUSED)

      result = call("https://safe.example.com/hook")

      expect(result.outcome).to eq("failed")
      expect(result.error_category).to eq("connection_failed")
      expect(result.http_status).to be_nil
    end

    it "records a timeout as failed/timeout" do
      stub_request(:post, "https://safe.example.com/hook").to_timeout

      result = call("https://safe.example.com/hook")

      expect(result.outcome).to eq("failed")
      expect(result.error_category).to eq("timeout")
    end

    it "truncates a response body larger than 4KB to exactly 4KB" do
      allow(DeliveryHistory).to receive(:legacy_enabled?).and_return(true)
      stub_request(:post, "https://safe.example.com/hook").to_return(status: 200, body: "x" * 10_000)

      result = call("https://safe.example.com/hook")

      expect(result.response_excerpt.bytesize).to eq(4 * 1024)
    end
  end

  describe "development allow-list" do
    around do |example|
      original = ENV["DEV_WEBHOOK_RECEIVER_HOSTS"]
      ENV["DEV_WEBHOOK_RECEIVER_HOSTS"] = "dev-webhook-receiver:4567"
      example.run
      ENV["DEV_WEBHOOK_RECEIVER_HOSTS"] = original
    end

    it "permits http:// and a private address for an allow-listed host only under Rails.env.development?" do
      allow(Rails.env).to receive(:development?).and_return(true)
      stub_request(:post, "http://dev-webhook-receiver:4567/").to_return(status: 200)

      result = call("http://dev-webhook-receiver:4567/", addresses: [ "172.20.0.5" ])
      expect(result.outcome).to eq("delivered")
    end

    it "rejects the identical destination outside development" do
      allow(Rails.env).to receive(:development?).and_return(false)

      result = call("http://dev-webhook-receiver:4567/", addresses: [ "172.20.0.5" ])
      expect(result.error_category).to eq("unsafe_destination")
    end
  end

  it "disables proxy inheritance and aborts before POST when the connected peer differs" do
    allow(Net::HTTP).to receive(:new).and_wrap_original do |constructor, *args|
      expect(args).to eq([ "safe.example.com", 443, nil ])
      constructor.call(*args).tap { |http| allow(http).to receive(:ipaddr).and_return("93.184.216.35") }
    end
    stub_request(:post, "https://safe.example.com/hook")
    result = call("https://safe.example.com/hook")
    expect(result.error_category).to eq("unsafe_destination")
    expect(a_request(:post, "https://safe.example.com/hook")).not_to have_been_made
  end

  it "blocks an IPv4-mapped non-public resolution before dialing" do
    expect(Net::HTTP).not_to receive(:new)
    expect(call("https://safe.example.com/hook", addresses: [ "::ffff:127.0.0.1" ]).error_category)
      .to eq("unsafe_destination")
  end

  it "discards raw receiver bodies after the history cutover" do
    allow(DeliveryHistory).to receive(:legacy_enabled?).and_return(false)
    stub_request(:post, "https://safe.example.com/hook").to_return(status: 200, body: "discarded data")
    expect(call("https://safe.example.com/hook").response_excerpt).to be_nil
  end
  it "retains the actual 400 response as an HTTP error" do
    stub_request(:post, "https://safe.example.com/hook").to_return(status: 400)
    expect(call("https://safe.example.com/hook")).to have_attributes(
      outcome: "failed", http_status: 400, error_category: "http_error"
    )
  end

  it "classifies malformed responses without inventing a status" do
    stub_request(:post, "https://safe.example.com/hook").to_raise(Net::HTTPBadResponse)
    expect(call("https://safe.example.com/hook")).to have_attributes(
      outcome: "failed", http_status: nil, error_category: "invalid_response"
    )
  end

  it "charges DNS and connection time against the same response deadline" do
    allow(Process).to receive(:clock_gettime).and_call_original
    time = 0.0
    allow(Process).to receive(:clock_gettime).with(Process::CLOCK_MONOTONIC) { time }
    resolver = instance_double(Resolv)
    allow(resolver).to receive(:getaddresses) do
      time += 4
      [ "93.184.216.34" ]
    end
    allow(Net::HTTP).to receive(:new).and_wrap_original do |constructor, *args|
      constructor.call(*args).tap do |http|
        allow(http).to receive(:ipaddr).and_return("93.184.216.34")
        allow(http).to receive(:start).and_wrap_original do |start|
          expect(http.open_timeout).to eq(5)
          time += 4
          start.call
        end
        allow(http).to receive(:request) do
          expect(http.read_timeout).to eq(2)
          raise Net::ReadTimeout
        end
      end
    end

    result = described_class.call(url: "https://safe.example.com/hook", headers: headers, body: body,
      resolver: resolver)
    expect(result).to have_attributes(error_category: "timeout", duration_ms: 8000)
  end
  it "captures a bounded Retry-After on a retryable status without retaining response content" do
    url = "https://receiver.example.com/hook"
    stub_request(:post, url).to_return(status: 503, headers: { "Retry-After" => "90000" }, body: "private")
    result = call(url)
    expect(result).to have_attributes(http_status: 503, retry_after_seconds: 86400, response_excerpt: nil)
    expect(result.observed_at).to be_present
  end

  it "distinguishes temporary resolver timeouts from negative results" do
    resolver = instance_double(Resolv)
    allow(resolver).to receive(:getaddresses).and_raise(Resolv::ResolvTimeout)
    result = described_class.call(url: "https://receiver.example.com/hook", headers: headers, body: body,
      resolver: resolver)
    expect(result).to have_attributes(error_category: "transient_dns", transient: true)

    allow(resolver).to receive(:getaddresses).and_return([])
    result = described_class.call(url: "https://receiver.example.com/hook", headers: headers, body: body,
      resolver: resolver)
    expect(result.error_category).to eq("dns_failure")
    expect(result.transient).not_to be_truthy
  end
end
