require "openssl"

# Pass the exact request bytes before JSON parsing.
def verify_hookrelay(secret:, timestamp:, signature:, version:, raw_body:, now: Time.now)
  return false unless version == "v1" && timestamp&.match?(/\A\d{1,12}\z/) && signature&.match?(/\A[0-9a-f]{64}\z/)
  return false if (now.to_i - Integer(timestamp, 10)).abs > 300

  expected = OpenSSL::HMAC.hexdigest("SHA256", secret, "#{timestamp}.#{raw_body}")
  OpenSSL.fixed_length_secure_compare(expected, signature)
end

if $PROGRAM_NAME == __FILE__
  secret_file, raw_body_file, timestamp, signature, version = ARGV
  abort("Usage: ruby webhook_receiver.rb SECRET_FILE BODY_FILE TIMESTAMP SIGNATURE VERSION") unless version

  verified = verify_hookrelay(secret: File.read(secret_file).strip, raw_body: File.binread(raw_body_file),
    timestamp:, signature:, version:)
  puts(verified ? "Verified" : "Invalid signature")
  exit(verified ? 0 : 1)
end
