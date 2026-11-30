class Workspace < ApplicationRecord
  has_many :applications, dependent: :restrict_with_exception

  validates :name, presence: true
  validates :api_token, presence: true, uniqueness: true
end
