module OperatorAuthHelper
  PRIVATE_HOST = "127.0.0.1:18443"
  PRIVATE_ORIGIN = "https://#{PRIVATE_HOST}"

  def use_private_ingress
    host! PRIVATE_HOST
    https!
  end

  def private_ingress_headers
    token = ENV["HOOKRELAY_PRIVATE_PROXY_TOKEN"]
    token ? { "X-HookRelay-Private-Proxy" => token } : {}
  end

  def private_mutation_headers
    get "/api/v1/operator/csrf", headers: private_ingress_headers
    token = response.parsed_body.dig("data", "csrf_token")
    private_ingress_headers.merge("Origin" => PRIVATE_ORIGIN, "X-CSRF-Token" => token)
  end

  def sign_in_operator(operator, password: "private-test-password")
    use_private_ingress
    post "/api/v1/operator/session", params: { email: operator.normalized_email, password: },
      headers: private_mutation_headers, as: :json
  end
end

RSpec.configure do |config|
  config.include OperatorAuthHelper, type: :request
end
