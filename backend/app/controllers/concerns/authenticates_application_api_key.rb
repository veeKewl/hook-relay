module AuthenticatesApplicationApiKey
  extend ActiveSupport::Concern

  included do
    before_action :authenticate_application_api_key!
  end

  private

  def authenticate_application_api_key!
    token = bearer_token
    key = token.present? ? ApplicationApiKey.authenticate(token) : nil

    if key.nil?
      render_error(:unauthenticated, "Missing or invalid API key", status: :unauthorized)
      return
    end

    Current.application = key.application
  end

  def bearer_token
    header = request.headers["Authorization"]
    return nil unless header.present?

    scheme, token = header.split(" ", 2)
    return nil unless scheme&.casecmp("Bearer")&.zero?

    token
  end
end
