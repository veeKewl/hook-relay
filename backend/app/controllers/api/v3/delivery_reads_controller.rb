module Api
  module V3
    class DeliveryReadsController < Api::V1::BaseController
      include AuthenticatesWorkspace

      rescue_from Deliveries::ReadPage::Invalid do |error|
        render_error(:validation_failed, error.message, status: :unprocessable_content)
      end

      private

      def scoped_delivery
        Current.workspace.deliveries.find(params[:delivery_id] || params[:id])
      end

      def page(scope, columns:, order:, context:, &serializer)
        context = [ Current.workspace.id, *context ]
        page = Deliveries::ReadPage.new(scope, columns:, direction: order,
          context:, cursor: params[:cursor], limit: params[:limit]).call
        render json: page.merge(data: page.fetch(:data).map(&serializer))
      end
    end
  end
end
