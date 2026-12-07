# Registration-time-only destination URL safety check (research.md §2 of
# specs/002-webhook-endpoints): scheme, literal private/loopback/link-local
# IP ranges, and a small hostname denylist — delegated to the shared
# DestinationSafety module (specs/003-event-ingestion-delivery research.md
# §7), which Deliveries::SafeRequestClient also uses for its delivery-time
# re-check, so the two never drift apart. Deliberately does NOT perform DNS
# resolution — see FR-004/FR-045: the same checks (plus full IP
# re-resolution) MUST be repeated immediately before every actual outbound
# delivery attempt, since a hostname validated here can resolve differently
# by delivery time (DNS rebinding). This check only rejects what is knowable
# from the submitted URL at this moment, without making any network call.
class SafeDestinationUrlValidator < ActiveModel::EachValidator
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

    host = uri.host
    port = uri.port

    if uri.scheme != "https"
      unless uri.scheme == "http" && DestinationSafety.dev_allowed_host?(host, port)
        record.errors.add(attribute, "must use the https:// scheme")
        return
      end
    end

    return if DestinationSafety.dev_allowed_host?(host, port)

    if (ip = DestinationSafety.literal_ip(host))
      record.errors.add(attribute, "must not resolve to a private, loopback, or link-local address") if DestinationSafety.unsafe_ip?(ip)
    elsif DestinationSafety.denylisted_hostname?(host)
      record.errors.add(attribute, "must not point at a known internal or metadata hostname")
    end
  end
end
