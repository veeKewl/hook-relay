module Api
  module V1
    class ApplicationsController < BaseController
      include AuthenticatesWorkspace
      include CursorPaginatable

      def index
        scope = Current.workspace.applications
                        .where(status: params[:status].presence || "active")
        scope = scope.where(environment: params[:environment]) if params[:environment].present?
        scope = scope.where("name ILIKE ?", "%#{sanitize_like(params[:q])}%") if params[:q].present?
        scope = scope.order(created_at: :asc, id: :asc)

        page = paginate_cursor(scope, cursor: params[:cursor], limit: params[:limit])

        render json: {
          data: page[:records].map { |app| serialize(app) },
          meta: { next_cursor: page[:next_cursor], limit: page[:limit] }
        }
      end

      def show
        application = find_application!
        render json: { data: serialize(application) }
      end

      def create
        application = Current.workspace.applications.build(create_params)

        if application.save
          render json: { data: serialize(application) }, status: :created
        else
          render_validation_errors(application)
        end
      end

      def update
        application = find_application!
        restricted_keys = update_params.keys & %w[name description environment]

        if application.archived? && restricted_keys.any?
          render_error(:validation_failed, "Application must be restored before editing",
                       status: :unprocessable_content, details: { status: [ "must be restored before editing" ] })
          return
        end

        if application.update(update_params)
          render json: { data: serialize(application) }
        else
          render_validation_errors(application)
        end
      end

      def archive
        application = find_application!
        result = application.archive!

        if result == :already_archived
          render json: { data: serialize(application),
            error: { code: "already_archived", message: "Already archived" } }
        else
          render json: { data: serialize(application) }
        end
      end

      def restore
        application = find_application!
        result = application.restore!

        case result
        when :conflict
          render_validation_errors(application)
        when :already_active
          render json: { data: serialize(application), error: { code: "already_active", message: "Already active" } }
        else
          render json: { data: serialize(application) }
        end
      end

      private

      def find_application!
        Current.workspace.applications.find(params[:id])
      end

      def create_params
        params.permit(:name, :description, :environment).merge(supported_event_types_param)
      end

      def update_params
        params.permit(:name, :description, :environment).merge(supported_event_types_param)
      end

      # Handled outside strong params' `permit(:key => [])` because that form
      # drops the key entirely when the client sends an explicit `null`
      # (the contract's documented way to revert to "supports everything").
      def supported_event_types_param
        return {} unless params.key?(:supported_event_types)

        value = params[:supported_event_types]
        { supported_event_types: value.nil? ? nil : Array(value).map(&:to_s) }
      end

      def serialize(application)
        {
          id: application.id,
          name: application.name,
          description: application.description,
          environment: application.environment,
          status: application.status,
          supported_event_types: application.supported_event_types,
          created_at: application.created_at.iso8601,
          updated_at: application.updated_at.iso8601,
          archived_at: application.archived_at&.iso8601
        }
      end
    end
  end
end
