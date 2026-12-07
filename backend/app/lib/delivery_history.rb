module DeliveryHistory
  def self.legacy_enabled?
    ENV["LEGACY_DELIVERY_HISTORY"] == "true"
  end
end
