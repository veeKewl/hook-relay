module Api
  module V3
    class DeliveryMetricsController < DeliveryReadsController
      def index
        render json: { data: query.summary }
      end

      def endpoints
        render json: query.endpoints(Current.workspace, cursor: params[:cursor], limit: params[:limit])
      end

      private

      def query
        Deliveries::MetricsQuery.new(Deliveries::ReportFilters.new(Current.workspace, params))
      end
    end
  end
end
