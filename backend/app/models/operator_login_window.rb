require "digest"

class OperatorLoginWindow < ApplicationRecord
  WINDOW = 15.minutes
  BUCKET_COUNT = 256

  class Limited < StandardError
    attr_reader :retry_after

    def initialize(retry_after)
      @retry_after = retry_after
      super("Too many sign-in attempts")
    end
  end

  def self.authenticate(email:, password:, remote_ip:, now: Time.current)
    expires_at = Time.at((now.to_i / WINDOW.to_i + 1) * WINDOW.to_i)
    limits = { bucket_for("email", email) => 5, bucket_for("ip", remote_ip) => 30 }

    transaction do
      limits.each_key { |bucket| create_or_find_by!(bucket:, expires_at:) }
      windows = where(bucket: limits.keys, expires_at:).order(:bucket).lock.to_a
      raise Limited, (expires_at - now).ceil if windows.any? { |window| window.failures >= limits.fetch(window.bucket) }

      operator = Operator.authenticate_by(normalized_email: email, password:)
      next operator if operator && operator.disabled_at.nil?

      windows.each { |window| window.increment!(:failures) }
      nil
    end
  end

  def self.bucket_for(scope, value)
    number = Digest::SHA256.hexdigest(value).first(8).to_i(16) % BUCKET_COUNT
    "#{scope}:#{number}"
  end
  private_class_method :bucket_for
end
