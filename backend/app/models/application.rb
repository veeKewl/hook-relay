class Application < ApplicationRecord
  ENVIRONMENTS = %w[development staging production].freeze
  STATUSES = %w[active archived].freeze

  belongs_to :workspace
  has_many :webhook_endpoints, dependent: :restrict_with_exception
  has_many :events, dependent: :restrict_with_exception
  has_many :deliveries, dependent: :restrict_with_exception
  has_many :application_api_keys, dependent: :destroy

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
  validate :supported_event_types_must_be_in_catalog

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

  def supported_event_types_must_be_in_catalog
    return if supported_event_types.nil?

    invalid = supported_event_types - EventType::CATALOG
    errors.add(:supported_event_types, "contains unsupported event type(s): #{invalid.join(', ')}") if invalid.any?
  end
end
