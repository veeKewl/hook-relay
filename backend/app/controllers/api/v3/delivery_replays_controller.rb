module Api
  module V3
    class DeliveryReplaysController < Api::V1::BaseController
      include AuthenticatesWorkspace

      rescue_from Deliveries::ReplayConfirmation::Invalid do |error|
        render_error(:validation_failed, error.message, status: :unprocessable_content)
      end

      rescue_from Deliveries::ReplayConfirmation::Conflict do |error|
        render_error(:confirmation_conflict, error.message, status: :conflict)
      end

      rescue_from ActionDispatch::Http::Parameters::ParseError do
        render_error(:invalid_json, "Supply a valid JSON object", status: :bad_request)
      end

      def preview
        confirmation = Deliveries::ReplayConfirmation.new(Current.workspace)
        render json: { data: confirmation.preview(request.request_parameters["delivery_ids"]) }
      end

      def create
        body = request.request_parameters
        confirmation = Deliveries::ReplayConfirmation.new(Current.workspace)
        ids = confirmation.register(*body.values_at("confirmation_id", "confirmation_token",
          "acknowledged_destination_change_ids"))
        items = Deliveries::ReplayAdmission.new(Current.workspace).call(ids)
        status = items.any? { |item| item.admission_status == "accepted" } ? :accepted : :ok
        receipts = items.map { |item| Deliveries::HistoryQuery.receipt(item, execution: false) }
        render json: { data: { confirmation_id: body["confirmation_id"], items: receipts } }, status:
      end
    end
  end
end
