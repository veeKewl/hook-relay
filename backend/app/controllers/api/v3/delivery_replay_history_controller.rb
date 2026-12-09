module Api
  module V3
    class DeliveryReplayHistoryController < DeliveryReadsController
      def index
        delivery = scoped_delivery
        receipts = delivery.replay_items.where.not(result_at: nil)
        page(receipts, columns: %w[result_at id], order: "desc",
          context: [ "replays", delivery.id ], &Deliveries::HistoryQuery.method(:receipt))
      end
    end
  end
end
