require "securerandom"
require "digest"

# A credential, scoped to exactly one Application, authenticating
# event-publishing requests on its behalf (spec FR-049–FR-053,
# research.md §6). Not a bcrypt hash like WebhookEndpoint's signing secret:
# an API key must be found by the token itself on every publish request,
# with no other identifier available, so it embeds a non-secret `lookup_id`
# for an O(1) indexed lookup, with the actual secret material hashed with a
# random per-row salt (fast SHA-256, not a deliberately slow KDF — the
# correct trade-off for a high-entropy machine credential rather than a
# human-chosen password).
class ApplicationApiKey < ApplicationRecord
  TOKEN_PREFIX = "hr_live_"
  LOOKUP_ID_LENGTH = 12
  TOKEN_LENGTH = TOKEN_PREFIX.bytesize + LOOKUP_ID_LENGTH + 64
  LOOKUP_ID_CHARS = ("0".."9").to_a + ("a".."z").to_a

  # See WebhookEndpoint's identical note: redacts these from #inspect,
  # serialization, and the SQL query logger's printed statements.
  self.filter_attributes += [ :key_salt, :key_digest ]

  belongs_to :application

  validates :label, presence: true, length: { maximum: 100 }

  # The plaintext token, held only in memory, never persisted — read it
  # immediately after .generate_for, it cannot be recovered afterward.
  attr_reader :plaintext_token

  def self.generate_for(application, label:)
    key = new(application: application, label: label)
    secret = SecureRandom.hex(32)

    key.lookup_id = generate_unique_lookup_id
    key.key_salt = SecureRandom.hex(16)
    key.key_digest = digest(key.key_salt, secret)
    key.display_prefix = "#{TOKEN_PREFIX}#{key.lookup_id.first(8)}"
    key.save!

    key.instance_variable_set(:@plaintext_token, "#{TOKEN_PREFIX}#{key.lookup_id}#{secret}")
    key
  end

  def self.authenticate(token)
    return nil unless token.is_a?(String) && token.bytesize == TOKEN_LENGTH && token.start_with?(TOKEN_PREFIX)

    remainder = token.delete_prefix(TOKEN_PREFIX)
    lookup_id = remainder[0, LOOKUP_ID_LENGTH]
    secret = remainder[LOOKUP_ID_LENGTH..]
    return nil if lookup_id.blank? || secret.blank?

    key = active.find_by(lookup_id: lookup_id)
    return nil unless key

    expected = digest(key.key_salt, secret)
    return nil unless ActiveSupport::SecurityUtils.secure_compare(expected, key.key_digest)

    key
  end

  def self.active
    where(revoked_at: nil)
  end

  def revoke!
    return :already_revoked if revoked_at.present?

    update!(revoked_at: Time.current)
    :revoked
  end

  def revoked?
    revoked_at.present?
  end

  def self.digest(salt, secret)
    Digest::SHA256.hexdigest("#{salt}#{secret}")
  end
  private_class_method :digest

  def self.generate_unique_lookup_id
    loop do
      candidate = Array.new(LOOKUP_ID_LENGTH) { LOOKUP_ID_CHARS.sample }.join
      break candidate unless exists?(lookup_id: candidate)
    end
  end
  private_class_method :generate_unique_lookup_id
end
