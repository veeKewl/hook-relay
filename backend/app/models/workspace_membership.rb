class WorkspaceMembership < ApplicationRecord
  belongs_to :operator
  belongs_to :workspace

  scope :active, -> { where(revoked_at: nil) }
end
