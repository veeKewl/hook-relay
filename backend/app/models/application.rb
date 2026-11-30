class Application < ApplicationRecord
  ENVIRONMENTS = %w[development staging production].freeze
  STATUSES = %w[active archived].freeze

  belongs_to :workspace

  before_validation :normalize_name

  validates :name, presence: true
  validates :name, length: { minimum: 2, maximum: 100 }, allow_blank: true
  # Only an active application's name must be unique: archived applications
  # neither need nor claim a unique name, so they're exempt from this check
  # entirely (archiving frees the name; restoring re-validates it).
  validates :name, uniqueness: {
    scope: :workspace_id,
    case_sensitive: false,
    conditions: -> { where(status: "active") }
  }, if: :active?
  validates :description, length: { maximum: 1000 }, allow_blank: true
  validates :environment, inclusion: { in: ENVIRONMENTS }
  validates :status, inclusion: { in: STATUSES }

  def archive!
    return :already_archived if archived?

    update!(status: "archived", archived_at: Time.current)
    :archived
  end

  def restore!
    return :already_active unless archived?

    self.status = "active"
    self.archived_at = nil

    unless valid?
      self.status = "archived"
      self.archived_at = archived_at || Time.current
      return :conflict
    end

    save!
    :restored
  end

  def archived?
    status == "archived"
  end

  def active?
    status == "active"
  end

  private

  def normalize_name
    self.name = name.strip if name.present?
  end
end
