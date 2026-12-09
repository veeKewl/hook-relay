#!/usr/bin/env ruby
# frozen_string_literal: true

# Local signature-verification test receiver (HookRelay spec User Story 8).
# Deliberately minimal and standalone: no database access, no internal
# credential — it learns a signing secret the same way a genuine external
# integrator would (POST /_control/secret, with the plaintext value a
# developer just copied from the dashboard's one-time reveal).
#
# Never started by a plain `docker compose up` — only
# `docker compose --profile dev up dev-webhook-receiver` — and never
# referenced by a production image.

require "webrick"
require_relative "signature_verification"
require_relative "response_scenario"
require "json"

STATE = {
  secret: nil,
  scenario: ResponseScenario.new,
  last_request: nil
}
MUTEX = Mutex.new

CAPTURE_HEADERS = %w[
  content-type x-hookrelay-event-id x-hookrelay-delivery-id x-hookrelay-attempt
  x-hookrelay-event-type x-hookrelay-timestamp x-hookrelay-signature-version
].freeze

server = WEBrick::HTTPServer.new(Port: 4567, Logger: WEBrick::Log.new($stdout), AccessLog: [])

server.mount_proc "/" do |req, res|
  if req.request_method == "POST"
    body = req.body.to_s
    timestamp = req.header["x-hookrelay-timestamp"]&.first
    signature = req.header["x-hookrelay-signature"]&.first

    response = MUTEX.synchronize do
      verified = SignatureVerification.valid?(secret: STATE[:secret], timestamp: timestamp, raw_body: body,
        signature: signature, version: req.header["x-hookrelay-signature-version"]&.first)
      headers = req.header.slice(*CAPTURE_HEADERS).transform_values(&:first)
      STATE[:last_request] = { headers: headers, body: body, signature_valid: verified }
      STATE[:scenario].record(headers: headers, verified: verified)
    end

    sleep(response.fetch("delay_seconds", 0))
    res.status = response.fetch("status")
    res["retry-after"] = response["retry_after"] if response["retry_after"]
    res.body = "ok"
  else
    res.status = 404
  end
end

server.mount_proc "/_control/secret" do |req, res|
  payload = JSON.parse(req.body.to_s)
  MUTEX.synchronize { STATE[:secret] = payload["secret"] }
  res.status = 200
  res.body = "ok"
end

server.mount_proc "/_control/respond_with" do |req, res|
  payload = JSON.parse(req.body.to_s)
  MUTEX.synchronize { STATE[:scenario].configure([{ "status" => payload["status"].to_i }]) }
  res.status = 200
  res.body = "ok"
end

server.mount_proc "/_control/last" do |_req, res|
  res["Content-Type"] = "application/json"
  res.body = MUTEX.synchronize { STATE[:last_request] }.to_json
end

server.mount_proc "/_control/scenario" do |req, res|
  next res.status = 405 unless req.request_method == "POST"

  payload = JSON.parse(req.body.to_s)
  MUTEX.synchronize { STATE[:scenario].configure(payload.fetch("responses")) }
  res.status = 200
  res.body = "ok"
rescue JSON::ParserError, ArgumentError, KeyError, NoMethodError
  res.status = 422
  res.body = "Invalid response scenario"
end

server.mount_proc "/_control/reset" do |req, res|
  next res.status = 405 unless req.request_method == "POST"

  MUTEX.synchronize do
    STATE[:scenario].reset
    STATE[:last_request] = nil
  end
  res.status = 200
  res.body = "ok"
end

server.mount_proc "/_control/captures" do |req, res|
  next res.status = 405 unless req.request_method == "GET"

  res["Content-Type"] = "application/json"
  res.body = MUTEX.synchronize { STATE[:scenario].captures }.to_json
end

trap("INT") { server.shutdown }
trap("TERM") { server.shutdown }
server.start
