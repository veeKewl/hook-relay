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
require "json"

STATE = {
  secret: nil,
  next_status: 200,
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

    signature_valid = MUTEX.synchronize do
      SignatureVerification.valid?(secret: STATE[:secret], timestamp: timestamp, raw_body: body,
        signature: signature, version: req.header["x-hookrelay-signature-version"]&.first)
    end

    MUTEX.synchronize do
      STATE[:last_request] = {
        headers: req.header.slice(*CAPTURE_HEADERS).transform_values(&:first),
        body: body,
        signature_valid: signature_valid
      }
    end

    status = MUTEX.synchronize { STATE[:next_status] }
    res.status = signature_valid ? status : 401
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
  MUTEX.synchronize { STATE[:next_status] = payload["status"].to_i }
  res.status = 200
  res.body = "ok"
end

server.mount_proc "/_control/last" do |_req, res|
  res["Content-Type"] = "application/json"
  res.body = MUTEX.synchronize { STATE[:last_request] }.to_json
end

trap("INT") { server.shutdown }
trap("TERM") { server.shutdown }
server.start
