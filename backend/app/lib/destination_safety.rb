require "ipaddr"

# Shared scheme/host/IP-range safety logic used by both the registration-time
# validator (SafeDestinationUrlValidator, literal-IP/hostname checks only,
# no DNS) and the delivery-time client (Deliveries::SafeRequestClient, which
# re-resolves and checks the actual resolved address). Extracted so both call
# sites share one denylist (research.md §7 of
# specs/003-event-ingestion-delivery) rather than risk drifting apart.
module DestinationSafety
  UNSAFE_RANGES = %w[
    0.0.0.0/8
    127.0.0.0/8
    ::1/128
    10.0.0.0/8
    172.16.0.0/12
    192.168.0.0/16
    100.64.0.0/10
    169.254.0.0/16
    fe80::/10
    169.254.169.254/32
    224.0.0.0/4
    ff00::/8
    192.0.2.0/24
    198.51.100.0/24
    203.0.113.0/24
    240.0.0.0/4
    fc00::/7
  ].map { |cidr| IPAddr.new(cidr) }.freeze

  DENYLISTED_HOSTNAMES = %w[localhost metadata.google.internal metadata.goog].freeze

  DEV_HOSTS_ENV_VAR = "DEV_WEBHOOK_RECEIVER_HOSTS"

  def self.literal_ip(host)
    IPAddr.new(host)
  rescue IPAddr::Error
    nil
  end

  # Normalizes an IPv4-mapped IPv6 address (e.g. ::ffff:169.254.169.254) to
  # its IPv4 form so the range checks below apply uniformly.
  def self.normalize(ip)
    str = ip.to_s
    if ip.ipv6? && str =~ /\A::ffff:(\d+\.\d+\.\d+\.\d+)\z/i
      IPAddr.new($1)
    else
      ip
    end
  end

  def self.unsafe_ip?(ip)
    normalized = normalize(ip)
    UNSAFE_RANGES.any? do |range|
      range.include?(normalized)
    rescue IPAddr::Error
      false
    end
  end

  def self.denylisted_hostname?(host)
    normalized = host.to_s.downcase
    DENYLISTED_HOSTNAMES.any? { |denied| normalized == denied || normalized.end_with?(".#{denied}") }
  end

  # The one, narrow, development-only amendment (spec FR-044): named
  # host:port (or bare host) entries from DEV_WEBHOOK_RECEIVER_HOSTS are
  # permitted over http:// and a private/loopback address — nothing else,
  # and never outside Rails.env.development?.
  def self.dev_allowed_host?(host, port)
    return false unless Rails.env.development?

    entries = ENV[DEV_HOSTS_ENV_VAR].to_s.split(",").map(&:strip).reject(&:empty?)
    entries.include?("#{host}:#{port}") || entries.include?(host.to_s)
  end
end
