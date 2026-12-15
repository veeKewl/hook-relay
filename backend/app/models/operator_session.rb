require "digest"

class OperatorSession < ApplicationRecord
  IDLE_LIMIT = 30.minutes
  LIFETIME = 8.hours
  TOKEN_FORMAT = /\A[0-9a-f]{64}\z/

  self.filter_attributes += [ :token_digest ]

  belongs_to :operator
  belongs_to :selected_workspace, class_name: "Workspace", optional: true

  scope :active, -> { where(revoked_at: nil) }

  def self.fetch(token, now: Time.current)
    return unless token.is_a?(String) && TOKEN_FORMAT.match?(token)

    session = active.includes(:operator)
      .where("expires_at > ? AND last_seen_at > ?", now, now - IDLE_LIMIT)
      .find_by(token_digest: Digest::SHA256.hexdigest(token))
    return unless session && session.operator.disabled_at.nil? &&
      session.operator.credential_version == session.credential_version

    active.where(id: session.id).where(last_seen_at: ...now).update_all(last_seen_at: now)
    session
  end

  def self.issue!(operator, workspace: nil, now: Time.current, expires_at: now + LIFETIME)
    token = SecureRandom.hex(32)
    record = create!(operator:, selected_workspace: workspace, token_digest: Digest::SHA256.hexdigest(token),
      credential_version: operator.credential_version, created_at: now, last_seen_at: now, expires_at:)
    [ record, token ]
  end

  def revolve!(workspace)
    account = operator
    account.with_lock do
      with_lock do
        now = Time.current
        if revoked_at || expires_at <= now || account.disabled_at? || account.credential_version != credential_version
          raise ActiveRecord::RecordNotFound
        end

        update!(revoked_at: now)
        self.class.issue!(account, workspace:, now:, expires_at:)
      end
    end
  end
end
