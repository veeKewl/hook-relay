module Api
  module V1
    class EventIngestionController < BaseController
      include AuthenticatesApplicationApiKey
      include PublishesEvents

      def create
        publish_event(Current.application)
      end
    end
  end
end
