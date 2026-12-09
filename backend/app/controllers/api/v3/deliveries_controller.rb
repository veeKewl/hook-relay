module Api
  module V3
    class DeliveriesController < DeliveryReadsController
      def index
        workspace = Current.workspace
        scope = workspace.deliveries.includes(:application, :event, :webhook_endpoint)
        application = Deliveries::ReadPage.find_filter(workspace.applications, params[:application_id])
        endpoint = Deliveries::ReadPage.find_filter(workspace.webhook_endpoints, params[:webhook_endpoint_id])
        event = Deliveries::ReadPage.find_filter(workspace.events, params[:event_id])
        status = params[:status].presence
        if (status && !Delivery::STATUSES.include?(status)) ||
            [ application&.id, endpoint&.application_id, event&.application_id ].compact.uniq.size > 1
          raise Deliveries::ReadPage::Invalid, "Choose a valid status and matching application, endpoint, and event"
        end

        scope = scope.where(application_id: application.id) if application
        scope = scope.where(webhook_endpoint_id: endpoint.id) if endpoint
        scope = scope.where(event_id: event.id) if event
        scope = scope.where(status: status) if status
        page(scope, columns: %w[created_at id], order: "desc",
          context: [ "deliveries", application&.id, endpoint&.id, event&.id, status ], &Deliveries::HistoryQuery.method(:summary))
      end

      def show
        delivery = scoped_delivery
        replay = delivery.replay_items.where(admission_status: "accepted").order(accepted_at: :desc, id: :desc).first
        render json: { data: Deliveries::HistoryQuery.summary(delivery).merge(
          latest_replay: replay && Deliveries::HistoryQuery.receipt(replay)) }
      end
    end
  end
end
