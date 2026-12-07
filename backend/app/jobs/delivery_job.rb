class DeliveryJob
  include Sidekiq::Job
  sidekiq_options retry: 0

  class ProcessingError < StandardError; end

  def perform(delivery_id)
    Deliveries::Dispatcher.new(delivery_id).call
  rescue StandardError => error
    raise ProcessingError, "Delivery #{delivery_id} interrupted (#{error.class.name})", cause: nil
  end
end
