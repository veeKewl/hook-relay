module Api
  module V3
    class DeliveryAttemptsController < DeliveryReadsController
      def index
        delivery = scoped_delivery
        page(delivery.attempts, columns: %w[attempt_number], order: "asc",
          context: [ "attempts", delivery.id ], &Deliveries::HistoryQuery.method(:attempt))
      end

      def show
        attempt = scoped_delivery.attempts.find(params[:id])
        render json: { data: Deliveries::HistoryQuery.attempt(attempt) }
      end
    end
  end
end
