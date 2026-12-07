require "ipaddr"

# Registration-time-only destination URL safety check (research.md §2):
# scheme, literal private/loopback/link-local IP ranges, and a small hostname
# denylist. Deliberately does NOT perform DNS resolution — see FR-004: the
# same checks (plus full IP re-resolution) MUST be repeated immediately
# before every actual outbound delivery attempt in a later phase, since a
# hostname validated here can resolve differently by delivery time (DNS
# rebinding). This check only rejects what is knowable from the submitted
# URL at this moment, without making any network call.
class SafeDestinationUrlValidator < ActiveModel::EachValidator
  DENYLISTED_HOSTNAMES = %w[localhost metadata.google.internal metadata.goog].freeze

  def validate_each(record, attribute, value)
    return if value.blank?

    uri = begin
      URI.parse(value)
    rescue URI::InvalidURIError
      nil
    end

    if uri.nil? || uri.host.blank?
      record.errors.add(attribute, "must be a well-formed URL")
      return
    end

    if uri.scheme != "https"
      record.errors.add(attribute, "must use the https:// scheme")
      return
    end

    host = uri.host

    if (ip = literal_ip(host))
      record.errors.add(attribute, "must not resolve to a private, loopback, or link-local address") if unsafe_ip?(ip)
    elsif denylisted_hostname?(host)
      record.errors.add(attribute, "must not point at a known internal or metadata hostname")
    end
  end

  private

  def literal_ip(host)
    IPAddr.new(host)
  rescue IPAddr::Error
    nil
  end

  def unsafe_ip?(ip)
    ip.loopback? || ip.link_local? || ip.private?
  end

  def denylisted_hostname?(host)
    normalized = host.downcase
    DENYLISTED_HOSTNAMES.any? { |denied| normalized == denied || normalized.end_with?(".#{denied}") }
  end
end
