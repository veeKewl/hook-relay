module Api
  module V1
    class ApplicationsController < BaseController
      include AuthenticatesWorkspace

      DEFAULT_LIMIT = 25
      MAX_LIMIT = 100

      def index
        scope = Current.workspace.applications
                        .where(status: params[:status].presence || "active")
        scope = scope.where(environment: params[:environment]) if params[:environment].present?
        scope = scope.where("name ILIKE ?", "%#{sanitize_like(params[:q])}%") if params[:q].present?
        scope = scope.order(created_at: :asc, id: :asc)
        scope = apply_cursor(scope, params[:cursor]) if params[:cursor].present?

        limit = clamp_limit(params[:limit])
        applications = scope.limit(limit + 1).to_a
        has_more = applications.length > limit
        applications = applications.first(limit)

        render json: {
          data: applications.map { |app| serialize(app) },
          meta: { next_cursor: has_more ? encode_cursor(applications.last) : nil, limit: limit }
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

        if application.archived?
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
          render json: { data: serialize(application), error: { code: "already_archived", message: "Already archived" } }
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
        params.permit(:name, :description, :environment)
      end

      def update_params
        params.permit(:name, :description, :environment)
      end

      def serialize(application)
        {
          id: application.id,
          name: application.name,
          description: application.description,
          environment: application.environment,
          status: application.status,
          created_at: application.created_at.iso8601,
          updated_at: application.updated_at.iso8601,
          archived_at: application.archived_at&.iso8601
        }
      end

      def clamp_limit(raw_limit)
        return DEFAULT_LIMIT if raw_limit.blank?

        raw_limit.to_i.clamp(1, MAX_LIMIT)
      end

      def sanitize_like(value)
        value.to_s.gsub(/[%_\\]/) { |char| "\\#{char}" }
      end

      def encode_cursor(application)
        Base64.urlsafe_encode64({ created_at: application.created_at.iso8601(6), id: application.id }.to_json)
      end

      def apply_cursor(scope, cursor)
        decoded = JSON.parse(Base64.urlsafe_decode64(cursor))
        scope.where(
          "(applications.created_at, applications.id) > (?, ?)",
          decoded["created_at"], decoded["id"]
        )
      rescue ArgumentError, JSON::ParserError
        scope
      end
    end
  end
end
