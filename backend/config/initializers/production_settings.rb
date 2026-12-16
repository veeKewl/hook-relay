if Rails.env.production?
  required = %w[
    SECRET_KEY_BASE DATABASE_HOST DATABASE_NAME DATABASE_USERNAME DATABASE_PASSWORD REDIS_URL
    ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY
    ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT HOOKRELAY_PRIVATE_PROXY_TOKEN HOOKRELAY_PUBLISH_DIGEST_KEY
    HOOKRELAY_PUBLIC_API_HOST HOOKRELAY_OPERATOR_ORIGIN
  ]
  missing = required.select { |name| ENV[name].blank? }
  abort("Missing required production settings: #{missing.join(', ')}") unless missing.empty?

  abort("Invalid production secret length") if ENV.fetch("SECRET_KEY_BASE").bytesize < 64 ||
    ENV.fetch("HOOKRELAY_PRIVATE_PROXY_TOKEN").bytesize < 32
  digest_key = ENV.fetch("HOOKRELAY_PUBLISH_DIGEST_KEY")
  abort("Invalid publish digest configuration") unless digest_key.match?(/\A[0-9a-f]{64}\z/i)
  abort("Invalid public API hostname") unless ENV.fetch("HOOKRELAY_PUBLIC_API_HOST").match?(/\A[a-z0-9.-]+\z/i)

  begin
    origin = URI.parse(ENV.fetch("HOOKRELAY_OPERATOR_ORIGIN"))
    valid_origin = origin.is_a?(URI::HTTPS) && origin.host.present? && origin.path.empty? &&
      origin.userinfo.nil? && origin.query.nil? && origin.fragment.nil?
    abort("Invalid operator origin") unless valid_origin
  rescue URI::InvalidURIError
    abort("Invalid operator origin")
  end

  abort("Production cannot enable legacy response capture") if ENV["LEGACY_DELIVERY_HISTORY"] == "true"
end
