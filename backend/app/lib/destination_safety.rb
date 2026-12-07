require "ipaddr"
require "uri"

module DestinationSafety
  # IANA special-purpose ranges plus non-unicast and translation addresses.
  BLOCKED_V4 = %w[
    0.0.0.0/8 10.0.0.0/8 100.64.0.0/10 127.0.0.0/8 169.254.0.0/16
    172.16.0.0/12 192.0.0.0/24 192.0.2.0/24 192.88.99.0/24 192.168.0.0/16
    198.18.0.0/15 198.51.100.0/24 203.0.113.0/24 224.0.0.0/3
  ].map { |range| IPAddr.new(range) }.freeze
  GLOBAL_V6 = IPAddr.new("2000::/3")
  BLOCKED_V6 = %w[2001::/23 2001:db8::/32 2002::/16 3fff::/20].map { |range| IPAddr.new(range) }.freeze
  DEVELOPMENT_RANGES = %w[127.0.0.0/8 10.0.0.0/8 172.16.0.0/12 192.168.0.0/16 ::1/128 fc00::/7]
    .map { |range| IPAddr.new(range) }.freeze
  METADATA_HOSTS = %w[metadata.google.internal metadata.goog].freeze
  METADATA_IPS = %w[169.254.169.254 fd00:ec2::254 100.100.100.200].map { |address| IPAddr.new(address) }.freeze

  def self.literal_ip(host)
    return if host.blank? || host.include?("/") || host.include?("%")

    IPAddr.new(host)
  rescue IPAddr::Error
    nil
  end

  def self.normalize(ip)
    ip.ipv4_mapped? ? ip.native : ip
  end

  def self.unsafe_ip?(ip)
    ip = normalize(ip)
    if ip.ipv4?
      BLOCKED_V4.any? { |range| range.include?(ip) }
    else
      !GLOBAL_V6.include?(ip) || BLOCKED_V6.any? { |range| range.include?(ip) }
    end
  end

  def self.dev_allowed_host?(host, port)
    return false unless Rails.env.development?

    ENV.fetch("DEV_WEBHOOK_RECEIVER_HOSTS", "").split(",").map(&:strip).include?("#{host}:#{port}")
  end

  def self.allowed_ip?(ip, development:)
    return false unless ip

    ip = normalize(ip)
    if development
      !METADATA_IPS.include?(ip) && DEVELOPMENT_RANGES.any? { |range| range.include?(ip) }
    else
      !unsafe_ip?(ip)
    end
  end

  def self.parse(url)
    uri = URI.parse(url)
    raise URI::InvalidURIError unless uri.is_a?(URI::HTTP) && uri.hostname.present? &&
      uri.userinfo.nil? && uri.port.between?(1, 65_535)

    uri
  end

  def self.allowed_url?(uri)
    host = uri.hostname
    development = dev_allowed_host?(host, uri.port)
    normalized = host.downcase.delete_suffix(".")
    return false if METADATA_HOSTS.any? { |name| normalized == name || normalized.end_with?(".#{name}") }
    return false if normalized == "localhost" && !development
    return false unless uri.scheme == "https" || development

    ip = literal_ip(host)
    return allowed_ip?(ip, development: development) if ip

    !host.match?(/[%:\[\]]/) && !host.match?(/\A[0-9.]+\z/)
  end

  def self.origin(url)
    uri = URI.parse(url)
    return unless uri.is_a?(URI::HTTP) && uri.host.present?

    "#{uri.scheme}://#{uri.host}#{":#{uri.port}" if uri.port != uri.default_port}"
  rescue URI::Error, ArgumentError
    nil
  end
end
