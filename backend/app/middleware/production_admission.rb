require "digest"

class ProductionAdmission
  def initialize(app)
    @app = app
  end

  def call(env)
    if AdmissionUsage.enabled? && env["PATH_INFO"].to_s.start_with?("/api/") && !service_probe?(env)
      denial = check(env)
      return denial if denial
    end

    @app.call(env)
  end

  private

  def service_probe?(env)
    return true if env["PATH_INFO"] == "/api/v1/health"

    env["PATH_INFO"] == "/api/v1/readiness" && env["REMOTE_ADDR"] == "127.0.0.1" &&
      env["HTTP_HOST"].to_s.split(":", 2).first == "127.0.0.1" &&
      env["HTTP_X_HOOKRELAY_PRIVATE_PROXY"].blank?
  end

  def check(env)
    # Aggregate by the server-side peer. Forwarded client identifiers are not accepted at this boundary.
    source = Digest::SHA256.hexdigest(env["REMOTE_ADDR"].to_s)
    AdmissionUsage.check_ingress!(source, at: Time.current)
    nil
  rescue AdmissionUsage::Denied => error
    result(429, "quota_exceeded", error.message, error.retry_after)
  rescue ActiveRecord::ConnectionNotEstablished, ActiveRecord::ConnectionTimeoutError, ActiveRecord::LockWaitTimeout
    result(503, "admission_unavailable", "Request admission is temporarily unavailable.", 5)
  end

  def result(status, code, message, retry_after)
    [ status, { "content-type" => "application/json", "retry-after" => retry_after.to_s },
      [ JSON.generate(error: { code: code, message: message }) ] ]
  end
end
