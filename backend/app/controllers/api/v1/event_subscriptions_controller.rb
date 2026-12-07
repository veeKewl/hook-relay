module Api
  module V1
    class EventSubscriptionsController < BaseController
      include AuthenticatesWorkspace

      before_action :find_endpoint!

      def create
        subscription = @endpoint.event_subscriptions.build(event_type: params[:event_type])

        if subscription.save
          render json: { data: serialize(subscription) }, status: :created
        elsif subscription.errors[:event_type].any? { |m| m.include?("has already been taken") }
          existing = @endpoint.event_subscriptions.find_by(event_type: params[:event_type])
          render json: {
            data: serialize(existing),
            error: { code: "already_subscribed", message: "Already subscribed to #{params[:event_type]}" }
          }
        else
          render_validation_errors(subscription)
        end
      end

      def destroy
        subscription = @endpoint.event_subscriptions.find(params[:id])
        subscription.destroy!
        render json: { data: { id: subscription.id, deleted: true } }
      end

      private

      def find_endpoint!
        @endpoint = Current.workspace.webhook_endpoints.find(params[:endpoint_id])
      end

      def serialize(subscription)
        {
          id: subscription.id,
          event_type: subscription.event_type,
          created_at: subscription.created_at.iso8601
        }
      end
    end
  end
end
