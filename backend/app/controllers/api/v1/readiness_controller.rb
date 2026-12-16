module Api
  module V1
    class ReadinessController < BaseController
      include PrivateOperatorAccess

      def show
        if Rails.env.production? && request.get_header("REMOTE_ADDR") == "127.0.0.1" &&
            request.host == "127.0.0.1" && request.get_header("HTTP_X_HOOKRELAY_PRIVATE_PROXY").blank?
          return render_probe
        end

        authenticate_private_operator!
        return if performed?
        unless Current.operator.operations_maintainer?
          return render_error(:forbidden, "Infrastructure access is required", status: :forbidden)
        end

        status = Deliveries::OperationalStatus.call
        render json: { data: status }, status: response_status(status.fetch(:admission))
      end

      private

      def render_probe
        status = Deliveries::OperationalStatus.database_status
        render json: { status: status == "ready" ? "ready" : "unavailable" }, status: response_status(status)
      end

      def response_status(status)
        status == "ready" ? :ok : :service_unavailable
      end
    end
  end
end
