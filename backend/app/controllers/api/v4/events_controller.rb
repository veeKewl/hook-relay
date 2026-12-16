module Api
  module V4
    class EventsController < Api::V1::EventsController
      before_action :verify_application_filter!, only: :index
    end
  end
end
