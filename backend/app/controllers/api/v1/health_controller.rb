module Api
  module V1
    class HealthController < BaseController
      def show
        if Rails.env.production?
          return render_not_found unless request.get_header("REMOTE_ADDR") == "127.0.0.1" && request.host == "127.0.0.1"

          return render json: { status: "ok" }, status: :ok
        end

        render json: { status: "ok", time: Time.current.iso8601 }, status: :ok
      end
    end
  end
end
