module AuthenticatesApplicationApiKey
  extend ActiveSupport::Concern

  included do
    before_action :require_public_ingestion!
    before_action :authenticate_application_api_key!
  end

  private

  def require_public_ingestion!
    return unless Rails.env.production?

    host = ENV["HOOKRELAY_PUBLIC_API_HOST"]
    if host.blank? || request.get_header("HTTP_HOST") != host || request.base_url != "https://#{host}"
      render_not_found
    end
  end

  def authenticate_application_api_key!
    response.headers["Cache-Control"] = "no-store"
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
    return nil unless scheme&.casecmp("Bearer")&.zero? && token&.bytesize == ApplicationApiKey::TOKEN_LENGTH

    token
  end
end
