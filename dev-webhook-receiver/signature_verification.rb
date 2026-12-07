require "openssl"

module SignatureVerification
  def self.valid?(secret:, timestamp:, raw_body:, signature:, version:, now: Time.now.to_i)
    return false unless version == "v1" && secret && timestamp&.match?(/\A[0-9]{1,20}\z/)
    return false unless signature&.match?(/\A[0-9a-f]{64}\z/)
    return false if (now - timestamp.to_i).abs > 300

    expected = OpenSSL::HMAC.hexdigest("SHA256", secret, "#{timestamp}.#{raw_body}")
    OpenSSL.secure_compare(expected, signature)
  end
end
