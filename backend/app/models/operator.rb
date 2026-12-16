class Operator < ApplicationRecord
  self.filter_attributes += [ :normalized_email, :password_digest ]

  has_secure_password reset_token: false
  has_many :workspace_memberships, dependent: :restrict_with_exception
  has_many :operator_sessions, dependent: :restrict_with_exception

  normalizes :normalized_email, with: ->(value) { value.strip.downcase }

  validates :normalized_email, presence: true, uniqueness: true, length: { maximum: 254 },
    format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :password, length: { minimum: 14 }, if: -> { password.present? }

  def active_workspaces
    Workspace.joins(:workspace_memberships).merge(workspace_memberships.active).order(:name, :id)
  end
end
