module ReadsDeliveryHistory
  extend ActiveSupport::Concern

  included do
    include AuthenticatesWorkspace
    include CursorPaginatable
  end

  def index
    retire_legacy_filter!("/api/v3/deliveries", :application_id, :event_id, :webhook_endpoint_id)
    return if performed?

    scope = Current.workspace.deliveries
    scope = scope.where(application_id: params[:application_id]) if params[:application_id].present?
    scope = scope.where(event_id: params[:event_id]) if params[:event_id].present?
    scope = scope.where(webhook_endpoint_id: params[:webhook_endpoint_id]) if params[:webhook_endpoint_id].present?
    scope = DeliveryHistory.filter_status(scope, params[:status]) if params[:status].present?
    scope = scope.order("deliveries.created_at DESC, deliveries.id DESC").preload(:original_attempts)

    page = paginate_cursor(scope, cursor: params[:cursor], limit: params[:limit], direction: :desc)

    render json: {
      data: page[:records].map { |delivery| serialize(delivery, include_excerpt: false) },
      meta: { next_cursor: page[:next_cursor], limit: page[:limit] }
    }
  end

  def show
    delivery = find_delivery!
    render json: { data: serialize(delivery, include_excerpt: true) }
  end

  private

  def find_delivery!
    Current.workspace.deliveries.find(params[:id])
  end
end
