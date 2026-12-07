require "net/http"
require "resolv"
require "openssl"
require "timeout"

module Deliveries
  class SafeRequestClient
    CONNECT_TIMEOUT = 5
    TOTAL_TIMEOUT = 10
    DNS_TIMEOUT = 2
    MAX_RESPONSE_BYTES = 4096
    Result = Struct.new(:outcome, :http_status, :duration_ms, :error_category, :response_excerpt,
      :request_started_at, keyword_init: true)

    def self.call(url:, headers:, body:, resolver: nil, before_send: nil, on_close: nil)
      new(url: url, headers: headers, body: body, resolver: resolver, before_send: before_send, on_close: on_close).call
    end

    def initialize(url:, headers:, body:, resolver:, before_send:, on_close:)
      @url = url
      @headers = headers
      @body = body
      @resolver = resolver
      @before_send = before_send
      @on_close = on_close
    end

    def call
      @started = monotonic_now
      @deadline = @started + TOTAL_TIMEOUT
      Timeout.timeout(TOTAL_TIMEOUT) do
        uri = DestinationSafety.parse(@url)
        return failed("unsafe_destination") unless DestinationSafety.allowed_url?(uri)

        ip = resolve_address(uri)
        return failed("unsafe_destination") unless ip

        send_request(uri, ip)
      end
    rescue Timeout::Error, Net::WriteTimeout
      failed("timeout")
    rescue URI::Error, ArgumentError
      failed("unsafe_destination")
    rescue OpenSSL::SSL::SSLError
      failed("tls_error")
    rescue Resolv::ResolvError, SocketError
      failed("dns_failure")
    rescue Net::HTTPBadResponse, Net::HTTPHeaderSyntaxError, EOFError
      failed("invalid_response")
    rescue IOError, SystemCallError
      failed("connection_failed")
    end

    private

    def resolve_address(uri)
      host = uri.hostname
      literal = DestinationSafety.literal_ip(host)
      resolver = @resolver || Resolv.new([ Resolv::Hosts.new, Resolv::DNS.new.tap { |dns| dns.timeouts = DNS_TIMEOUT } ])
      addresses = literal ? [ literal.to_s ] : resolver.getaddresses(host)
      development = DestinationSafety.dev_allowed_host?(host, uri.port)
      addresses.filter_map { |address| DestinationSafety.literal_ip(address) }
        .find { |address| DestinationSafety.allowed_ip?(address, development: development) }
    end

    def send_request(uri, ip)
      http = Net::HTTP.new(uri.hostname, uri.port, nil)
      http.ipaddr = ip.to_s
      http.use_ssl = uri.scheme == "https"
      http.verify_mode = OpenSSL::SSL::VERIFY_PEER if http.use_ssl?
      http.verify_hostname = true if http.use_ssl?
      http.max_retries = 0
      http.open_timeout = [ CONNECT_TIMEOUT, remaining ].min
      http.read_timeout = http.write_timeout = remaining
      request = Net::HTTP::Post.new(uri.request_uri, @headers)
      request.body = @body
      excerpt = +"".b

      catch(:response_complete) do
        Timeout.timeout(http.open_timeout) { http.start }
        peer = DestinationSafety.literal_ip(http.ipaddr)
        return failed("unsafe_destination") unless peer && DestinationSafety.normalize(peer) == DestinationSafety.normalize(ip)

        http.read_timeout = http.write_timeout = remaining
        return failed("interrupted") if @before_send && !@before_send.call

        @request_started_at = Time.current
        http.request(request) do |response|
          raise Net::HTTPBadResponse unless response.code.match?(/\A[2-5]\d\d\z/)

          @http_status = response.code.to_i
          throw :response_complete unless DeliveryHistory.legacy_enabled?

          response.read_body do |chunk|
            excerpt << chunk.b.byteslice(0, MAX_RESPONSE_BYTES - excerpt.bytesize)
            throw :response_complete if excerpt.bytesize >= MAX_RESPONSE_BYTES
          end
        end
      end

      if @http_status.between?(200, 299)
        result(outcome: "delivered", response_excerpt: legacy_excerpt(excerpt))
      else
        category = @http_status.between?(300, 399) ? "redirect_not_followed" : "http_error"
        result(outcome: "failed", error_category: category, response_excerpt: legacy_excerpt(excerpt))
      end
    ensure
      http.finish if http&.started?
      @on_close&.call(@request_started_at)
    end

    def legacy_excerpt(excerpt)
      excerpt.force_encoding(Encoding::UTF_8).scrub if DeliveryHistory.legacy_enabled?
    end

    def remaining
      time = @deadline - monotonic_now
      raise Timeout::Error if time <= 0

      time
    end

    def result(**attributes)
      Result.new(**attributes, http_status: @http_status, request_started_at: @request_started_at,
        duration_ms: ((monotonic_now - @started) * 1000).round)
    end

    def failed(category)
      result(outcome: "failed", error_category: category)
    end

    def monotonic_now
      Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end
  end
end
