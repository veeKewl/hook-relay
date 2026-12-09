class DeliveryJob
  include Sidekiq::Job
  sidekiq_options retry: 0

  class ProcessingError < StandardError; end

  def perform(delivery_id, application_id = nil, generation = nil)
    if application_id && generation
      Deliveries::ModernDispatcher.new(delivery_id, application_id, generation).call
    else
      Deliveries::Dispatcher.new(delivery_id).call
    end
  rescue StandardError => error
    raise ProcessingError, "Delivery #{delivery_id} interrupted (#{error.class.name})", cause: nil
  end
end
