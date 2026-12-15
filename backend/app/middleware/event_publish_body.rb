require "stringio"
require "timeout"

class EventPublishBody
  MAX_BYTES = 256 * 1024
  BODY_KEY = "hookrelay.publish_body"
  OVERFLOW_KEY = "hookrelay.publish_overflow"
  TIMEOUT_KEY = "hookrelay.publish_timeout"
  PATH = %r{\A/api/v1/(?:applications/[^/]+/)?events(?:\.[^/]+)?/?\z}

  def initialize(app)
    @app = app
  end

  def call(env)
    return @app.call(env) unless env["REQUEST_METHOD"] == "POST" && PATH.match?(Rack::Utils.unescape_path(env["PATH_INFO"].to_s))

    body = if env["CONTENT_LENGTH"].to_i <= MAX_BYTES
      read_with_deadline(env)
    end
    env[OVERFLOW_KEY] = body.nil? || body.bytesize > MAX_BYTES
    env[BODY_KEY] = body unless env[OVERFLOW_KEY]
    env["rack.input"] = StringIO.new
    env["CONTENT_LENGTH"] = "0"
    env.delete("HTTP_TRANSFER_ENCODING")
    @app.call(env)
  end

  private

  def read_with_deadline(env)
    input = env.fetch("rack.input")
    return read_body(input) unless AdmissionUsage.enabled?

    Timeout.timeout(AdmissionUsage.limit("PUBLISH_BODY_TIMEOUT_SECONDS", 5)) { read_body(input) }
  rescue Timeout::Error
    env[TIMEOUT_KEY] = true
    nil
  end

  def read_body(input)
    body = +"".b
    while body.bytesize <= MAX_BYTES
      chunk = input.read([ 16_384, MAX_BYTES + 1 - body.bytesize ].min)
      break if chunk.nil? || chunk.empty?

      body << chunk
    end
    body
  end
end
