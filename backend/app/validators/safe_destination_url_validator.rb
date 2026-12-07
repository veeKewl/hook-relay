class SafeDestinationUrlValidator < ActiveModel::EachValidator
  def validate_each(record, attribute, value)
    return if value.blank?

    uri = DestinationSafety.parse(value)
    return if DestinationSafety.allowed_url?(uri)

    message = if uri.scheme == "http" && !DestinationSafety.dev_allowed_host?(uri.hostname, uri.port)
      "must use the https:// scheme"
    else
      "must use a public destination"
    end
    record.errors.add(attribute, message)
  rescue URI::Error, ArgumentError
    record.errors.add(attribute, "must be a well-formed HTTP(S) URL without credentials")
  end
end
