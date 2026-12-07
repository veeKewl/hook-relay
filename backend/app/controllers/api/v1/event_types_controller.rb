module Api
  module V1
    class EventTypesController < BaseController
      include AuthenticatesWorkspace

      def index
        render json: { data: EventType::CATALOG }
      end
    end
  end
end
