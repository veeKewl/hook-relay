module EventType
  CATALOG = %w[
    order.created order.updated order.cancelled
    payment.succeeded payment.failed
    invoice.paid customer.created subscription.updated task.completed
  ].freeze

  def self.valid?(name)
    CATALOG.include?(name)
  end

  def self.supported_by?(application, name)
    application.supported_event_types.nil? ? valid?(name) : application.supported_event_types.include?(name)
  end
end
