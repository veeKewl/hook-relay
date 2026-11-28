module Api
  module V1
    class HealthController < BaseController
      def show
        render json: { status: "ok", time: Time.current.iso8601 }, status: :ok
      end
    end
  end
end
