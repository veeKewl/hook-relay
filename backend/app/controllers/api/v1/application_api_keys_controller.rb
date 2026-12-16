module Api
  module V1
    class ApplicationApiKeysController < BaseController
      include AuthenticatesWorkspace

      def create
        application = find_application!
        key = ApplicationApiKey.transaction do
          created = ApplicationApiKey.generate_for(application, label: params[:label])
          AuditRecord.record_operator!(action: "application_key.issue", target_id: created.id, application:)
          created
        end

        render json: { data: serialize_with_token(key) }, status: :created
      rescue ActiveRecord::RecordInvalid => e
        render_validation_errors(e.record)
      end

      def index
        application = find_application!
        keys = application.application_api_keys.order(created_at: :desc)

        render json: { data: keys.map { |key| serialize(key) } }
      end

      def destroy
        application = find_application!
        key = application.application_api_keys.find(params[:id])
        key.with_lock do
          if key.revoke! == :revoked
            AuditRecord.record_operator!(action: "application_key.revoke", target_id: key.id, application:)
          end
        end

        render json: { data: serialize(key) }
      end

      private

      def find_application!
        Current.workspace.applications.find(params[:application_id])
      end

      def serialize(key)
        {
          id: key.id,
          application_id: key.application_id,
          label: key.label,
          display_prefix: key.display_prefix,
          revoked_at: key.revoked_at&.iso8601,
          created_at: key.created_at.iso8601
        }
      end

      def serialize_with_token(key)
        serialize(key).merge(api_key: key.plaintext_token)
      end
    end
  end
end
