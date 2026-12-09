class DeliveryReplayItem < ApplicationRecord
  self.filter_attributes += [ :destination_url, :confirmation_digest ]

  belongs_to :delivery
  belongs_to :application
  belongs_to :workspace
end
