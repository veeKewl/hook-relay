module Api
  module V1
    class RetryPoliciesController < BaseController
      include AuthenticatesWorkspace

      rescue_from ActionDispatch::Http::Parameters::ParseError do
        render_error(:invalid_json, "Supply a valid JSON object", status: :bad_request)
      end

      def show
        render json: { data: serialize(target) }
      end

      def update
        record = target
        key = record.is_a?(WebhookEndpoint) ? "override" : "policy"
        body = request.request_parameters
        raise ArgumentError, "Supply #{key}" unless body.key?(key)

        record.with_lock do
          Deliveries::RetryPolicy.replace!(record, body[key])
          application = record.is_a?(Application) ? record : record.application
          AuditRecord.record_operator!(action: "retry_policy.update", target_id: record.id, application:)
        end
        render json: { data: serialize(record) }
      rescue ArgumentError => error
        render_error(:validation_failed, error.message, status: :unprocessable_content,
          details: { key => [ error.message ] })
      end

      private

      def target
        if params[:endpoint_id]
          Current.workspace.webhook_endpoints.find(params[:endpoint_id])
        else
          Current.workspace.applications.find(params[:application_id])
        end
      end

      def serialize(record)
        values = Deliveries::RetryPolicy.read(record)
        return { policy: values } unless record.is_a?(WebhookEndpoint)

        override = values["enabled"].nil? ? nil : values
        { override: override, effective_policy: override || Deliveries::RetryPolicy.read(record.application),
          source: override ? "endpoint" : "application" }
      end
    end
  end
end
