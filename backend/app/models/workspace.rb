class Workspace < ApplicationRecord
  self.filter_attributes += [ :api_token ]

  has_many :workspace_memberships, dependent: :restrict_with_exception
  has_many :applications, dependent: :restrict_with_exception
  has_many :webhook_endpoints, through: :applications
  has_many :events, through: :applications
  has_many :deliveries, through: :applications
  has_many :application_api_keys, through: :applications

  validates :name, presence: true
  validates :api_token, presence: true, unless: -> { Rails.env.production? }
  validates :api_token, uniqueness: true, allow_nil: true
end
