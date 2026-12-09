module Api
  module V3
    class FailedDeliveriesController < DeliveryReadsController
      def index
        query = Deliveries::FailedDeliveriesQuery.new(Current.workspace, params)
        page(query.scope, columns: %w[last_terminal_failed_at id], order: "desc", context: query.keys,
          &Deliveries::HistoryQuery.method(:summary))
      end
    end
  end
end
