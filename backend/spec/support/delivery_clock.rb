module DeliveryClock
  def set_delivery_clock(time)
    allow(Delivery).to receive(:database_time).and_return(time)
  end
end

RSpec.configure do |config|
  config.include DeliveryClock
end
