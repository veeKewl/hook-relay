module Api
  module V4
    class EndpointsController < Api::V1::EndpointsController
      before_action :verify_application_filter!, only: :index
    end
  end
end
