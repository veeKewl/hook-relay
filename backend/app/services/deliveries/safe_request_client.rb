require "net/http"
require "resolv"
require "openssl"
require "timeout"

module Deliveries
  # Shared SSRF-safe, TOCTOU-safe outbound HTTP client (spec FR-022–FR-025,
  # FR-044–FR-047; research.md §7–§8 of specs/003-event-ingestion-delivery).
  # Uses Net::HTTP directly rather than Faraday: pinning a connection to a
  # pre-resolved IP while independently controlling the Host header and TLS
  # SNI name is only exposed by Net::HTTP#ipaddr=, confirmed (via
  # Net::HTTP#connect's @address/conn_address split) to keep SNI and
  # certificate verification on the hostname, not the pinned IP.
  class SafeRequestClient
    CONNECT_TIMEOUT = 5
    TOTAL_TIMEOUT = 10
    DNS_TIMEOUT = 2
    MAX_RESPONSE_BYTES = 4 * 1024

    Result = Struct.new(:outcome, :http_status, :duration_ms, :error_category, :response_excerpt, keyword_init: true)

    def self.call(url:, headers:, body:, resolver: nil)
      new(url: url, headers: headers, body: body, resolver: resolver).call
    end

    # `resolver` is injectable (a #getaddresses(host)-compatible object)
    # specifically so specs can stub DNS resolution without touching the
    # network — production code always uses the real Resolv-based default.
    def initialize(url:, headers:, body:, resolver: nil)
      @uri = URI.parse(url)
      @headers = headers
      @body = body
      @resolver = resolver || Resolv.new([ Resolv::Hosts.new, Resolv::DNS.new.tap { |d| d.timeouts = DNS_TIMEOUT } ])
    end

    def call
      start_time = monotonic_now
      deadline = start_time + TOTAL_TIMEOUT

      return unsafe_result unless scheme_allowed?

      resolved_ip = resolve_safe_address
      return unsafe_result unless resolved_ip

      perform_request(resolved_ip, deadline, start_time)
    end

    private

    def monotonic_now
      Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end

    def scheme_allowed?
      return true if @uri.scheme == "https"

      @uri.scheme == "http" && DestinationSafety.dev_allowed_host?(@uri.host, @uri.port)
    end

    # Resolves once; TOCTOU-safe because #perform_request connects to this
    # exact address (Net::HTTP#ipaddr=), never re-resolving.
    def resolve_safe_address
      host = @uri.host
      dev_allowed = DestinationSafety.dev_allowed_host?(host, @uri.port)
      addresses = resolve_all(host)
      return nil if addresses.empty?

      return addresses.first if dev_allowed

      addresses.find do |addr|
        ip = DestinationSafety.literal_ip(addr)
        ip && !DestinationSafety.unsafe_ip?(ip)
      end
    end

    def resolve_all(host)
      literal = DestinationSafety.literal_ip(host)
      return [ literal.to_s ] if literal

      @resolver.getaddresses(host)
    rescue StandardError
      []
    end

    def perform_request(resolved_ip, deadline, start_time)
      http = Net::HTTP.new(@uri.host, @uri.port)
      http.ipaddr = resolved_ip
      http.use_ssl = (@uri.scheme == "https")
      http.open_timeout = [ CONNECT_TIMEOUT, remaining(deadline) ].min
      http.read_timeout = remaining(deadline)
      http.write_timeout = remaining(deadline) if http.respond_to?(:write_timeout=)

      request = Net::HTTP::Post.new(@uri.request_uri.presence || "/", @headers)
      request.body = @body

      captured_body = +""
      response = nil

      http.start do |conn|
        conn.request(request) do |resp|
          response = resp
          resp.read_body do |chunk|
            captured_body << chunk if captured_body.bytesize < MAX_RESPONSE_BYTES
            raise Timeout::Error, "total request deadline exceeded" if monotonic_now > deadline
          end
        end
      end

      build_result(response, captured_body, start_time)
    rescue Net::OpenTimeout, Timeout::Error, Net::ReadTimeout
      failed_result("timeout", start_time)
    rescue OpenSSL::SSL::SSLError
      failed_result("tls_error", start_time)
    rescue SocketError, Resolv::ResolvError
      failed_result("dns_failure", start_time)
    rescue StandardError
      failed_result("connection_failed", start_time)
    end

    def remaining(deadline)
      [ deadline - monotonic_now, 0.1 ].max
    end

    def build_result(response, captured_body, start_time)
      duration_ms = elapsed_ms(start_time)
      status = response.code.to_i
      excerpt = captured_body.byteslice(0, MAX_RESPONSE_BYTES)

      if status.between?(200, 299)
        Result.new(outcome: "delivered", http_status: status, duration_ms: duration_ms, response_excerpt: excerpt)
      elsif status.between?(300, 399)
        Result.new(outcome: "failed", http_status: status, duration_ms: duration_ms,
                   error_category: "redirect_not_followed", response_excerpt: excerpt)
      else
        Result.new(outcome: "failed", http_status: status, duration_ms: duration_ms,
                   error_category: "http_error", response_excerpt: excerpt)
      end
    end

    def failed_result(category, start_time)
      Result.new(outcome: "failed", error_category: category, duration_ms: elapsed_ms(start_time))
    end

    def unsafe_result
      Result.new(outcome: "failed", error_category: "unsafe_destination")
    end

    def elapsed_ms(start_time)
      ((monotonic_now - start_time) * 1000).round
    end
  end
end
