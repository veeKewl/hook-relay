module Api
  module V1
    class EndpointsController < BaseController
      include AuthenticatesWorkspace
      include CursorPaginatable

      def index
        scope = Current.workspace.webhook_endpoints
                        .where(status: params[:status].presence || "active")
        scope = scope.where(application_id: params[:application_id]) if params[:application_id].present?
        scope = scope.where("webhook_endpoints.name ILIKE ?", "%#{sanitize_like(params[:q])}%") if params[:q].present?
        scope = scope.order("webhook_endpoints.created_at ASC, webhook_endpoints.id ASC")

        page = paginate_cursor(scope, cursor: params[:cursor], limit: params[:limit])

        render json: {
          data: page[:records].map { |endpoint| serialize(endpoint) },
          meta: { next_cursor: page[:next_cursor], limit: page[:limit] }
        }
      end

      def create
        application = Current.workspace.applications.find(params[:application_id])
        endpoint = application.webhook_endpoints.build(endpoint_params)
        failed_record = nil

        ActiveRecord::Base.transaction do
          unless endpoint.save
            failed_record = endpoint
            raise ActiveRecord::Rollback
          end

          Array(params[:event_types]).each do |event_type|
            subscription = endpoint.event_subscriptions.build(event_type: event_type)
            unless subscription.save
              failed_record = subscription
              raise ActiveRecord::Rollback
            end
          end
        end

        if failed_record
          render_validation_errors(failed_record)
        else
          render json: { data: serialize_with_secret(endpoint) }, status: :created
        end
      end

      def show
        endpoint = find_endpoint!
        render json: { data: serialize(endpoint) }
      end

      def update
        endpoint = find_endpoint!

        if endpoint.update(endpoint_params)
          render json: { data: serialize(endpoint) }
        else
          render_validation_errors(endpoint)
        end
      end

      def rotate_secret
        endpoint = find_endpoint!
        endpoint.rotate_secret!
        render json: { data: serialize_with_secret(endpoint) }
      end

      private

      def find_endpoint!
        Current.workspace.webhook_endpoints.find(params[:id])
      end

      def endpoint_params
        params.permit(:name, :destination_url, :description, :status)
      end

      def serialize(endpoint)
        {
          id: endpoint.id,
          application_id: endpoint.application_id,
          name: endpoint.name,
          destination_url: endpoint.destination_url,
          description: endpoint.description,
          status: endpoint.status,
          signing_secret_prefix: endpoint.signing_secret_prefix,
          secret_rotated_at: endpoint.secret_rotated_at.iso8601,
          needs_secret_rotation: endpoint.needs_secret_rotation?,
          subscribed_event_types: endpoint.event_subscriptions.map { |s|
            { id: s.id, event_type: s.event_type, created_at: s.created_at.iso8601 }
          },
          created_at: endpoint.created_at.iso8601,
          updated_at: endpoint.updated_at.iso8601
        }
      end

      def serialize_with_secret(endpoint)
        serialize(endpoint).merge(signing_secret: endpoint.plaintext_secret)
      end
    end
  end
end
