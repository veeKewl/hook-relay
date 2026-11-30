module Api
  module V1
    class BaseController < ActionController::API
      rescue_from ActiveRecord::RecordNotFound, with: :render_not_found

      private

      def render_error(code, message, status:, details: nil)
        error = { code: code, message: message }
        error[:details] = details if details.present?
        render json: { error: error }, status: status
      end

      def render_not_found
        render_error(:not_found, "Record not found", status: :not_found)
      end

      def render_validation_errors(record)
        details = record.errors.to_hash(true).transform_values { |messages| messages }
        render_error(:validation_failed, record.errors.full_messages.first || "Validation failed",
                     status: :unprocessable_content, details: details)
      end
    end
  end
end
