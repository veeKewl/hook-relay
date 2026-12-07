module Api
  module V1
    module Applications
      class EventsController < Api::V1::BaseController
        include AuthenticatesWorkspace
        include PublishesEvents

        def create
          publish_event(Current.workspace.applications.find(request.path_parameters.fetch(:application_id)))
        end
      end
    end
  end
end
