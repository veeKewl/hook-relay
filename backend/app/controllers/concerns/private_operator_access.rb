require "digest"
require "uri"

module PrivateOperatorAccess
  extend ActiveSupport::Concern

  SESSION_COOKIE = "__Host-hookrelay_session"
  CONTEXT_COOKIE = "__Host-hookrelay_csrf"
  CSRF_PURPOSE = "operator-csrf"
  COOKIE_SETTINGS = { path: "/", secure: true, httponly: true, same_site: :strict }.freeze
  DEFAULT_ORIGIN = "https://127.0.0.1:18443"

  private

  def operator_origin
    ENV.fetch("HOOKRELAY_OPERATOR_ORIGIN", DEFAULT_ORIGIN)
  end

  def private_operator_request?
    origin = URI.parse(operator_origin)
    return false unless origin.scheme == "https" && request.base_url == operator_origin &&
      request.get_header("HTTP_HOST") == origin.authority

    return true unless Rails.env.production?

    expected = ENV["HOOKRELAY_PRIVATE_PROXY_TOKEN"]
    supplied = request.get_header("HTTP_X_HOOKRELAY_PRIVATE_PROXY")
    expected.present? && supplied.present? && ActiveSupport::SecurityUtils.secure_compare(expected, supplied)
  rescue URI::InvalidURIError
    false
  end

  def require_private_operator_ingress
    response.headers["Cache-Control"] = "no-store"
    render_not_found unless private_operator_request?
  end

  def authenticate_private_operator!
    require_private_operator_ingress
    return if performed?

    assign_operator_session
    return if Current.operator_session

    render_error(:unauthenticated, "Sign in to continue", status: :unauthorized)
  end

  def assign_operator_session
    session = OperatorSession.fetch(request.cookies[SESSION_COOKIE])
    if session && session.operator.updated_at > session.created_at
      session, token = session.revolve!(session.selected_workspace)
      set_operator_cookie(SESSION_COOKIE, token, expires: session.expires_at)
    end
    Current.operator_session = session
    Current.operator = session&.operator
    Current.request_id = request.request_id
  rescue ActiveRecord::RecordNotFound
    # A concurrent request already renewed or revoked this session.
    Current.operator_session = Current.operator = nil
  end

  def verify_operator_csrf!
    token = request.headers["X-CSRF-Token"]
    binding = operator_csrf_binding
    if request.origin == operator_origin && binding && token.is_a?(String) && token.bytesize <= 512 &&
        csrf_verifier.verified(token, purpose: CSRF_PURPOSE) == binding
      return
    end

    render_error(:invalid_csrf, "Refresh and try again", status: :forbidden)
  end

  def operator_csrf_binding
    return [ "session", Current.operator_session.id ] if Current.operator_session

    context = request.cookies[CONTEXT_COOKIE]
    [ "browser", Digest::SHA256.hexdigest(context) ] if context.is_a?(String) && OperatorSession::TOKEN_FORMAT.match?(context)
  end

  def new_operator_csrf_context
    value = SecureRandom.hex(32)
    set_operator_cookie(CONTEXT_COOKIE, value, expires: 10.minutes.from_now)
    [ "browser", Digest::SHA256.hexdigest(value) ]
  end

  def csrf_verifier
    Rails.application.message_verifier(CSRF_PURPOSE)
  end

  def set_operator_cookie(name, value, expires:)
    Rack::Utils.set_cookie_header!(response.headers, name, COOKIE_SETTINGS.merge(value:, expires:))
  end

  def clear_operator_cookie(name)
    Rack::Utils.delete_cookie_header!(response.headers, name, COOKIE_SETTINGS)
  end
end
