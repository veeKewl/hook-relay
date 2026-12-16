module Deliveries
  module Diagnostics
    MESSAGES = {
      "http_error" => "The receiver returned an HTTP error.",
      "invalid_response" => "The receiver returned an invalid HTTP response.",
      "redirect_not_followed" => "The receiver redirected the request.",
      "timeout" => "The receiver request timed out.",
      "connection_failed" => "Could not connect to the receiver.",
      "dns_failure" => "Could not resolve the receiver address.",
      "transient_dns" => "Receiver name resolution timed out.",
      "tls_error" => "The receiver certificate could not be verified.",
      "unsafe_destination" => "The destination failed the outbound safety checks.",
      "secret_needs_rotation" => "Rotate the endpoint signing secret before sending.",
      "interrupted" => "Processing was interrupted. The receiver outcome may be unknown.",
      "outcome_unknown" => "HookRelay could not confirm whether the receiver accepted the request.",
      "not_sent" => "Processing stopped before the request was sent.",
      "attempts_exhausted" => "The delivery used all automatic attempts.",
      "permanent_failure" => "Delivery failed and has no automatic retry scheduled.",
      "retries_disabled" => "Automatic retries were disabled for this delivery.",
      "endpoint_inactive" => "The application or endpoint is no longer active.",
      "destination_changed" => "The endpoint URL changed. Review the current destination before replaying.",
      "unresolved_send" => "Replay is unavailable while a previous attempt may still send.",
      "work_in_progress" => "The delivery already has work in progress.",
      "not_failed" => "Only terminally failed deliveries can be replayed.",
      "payload_expired" => "The replay window ended for this event payload.",
      "stale_failure" => "The delivery changed after this replay was reviewed.",
      "delivery_capacity_full" => "Outstanding delivery capacity is full. Try again when capacity is available.",
      "delivery_rate_limit" => "This delivery reached its hourly replay limit.",
      "workspace_rate_limit" => "This workspace reached its hourly replay limit."
    }.freeze

    def self.reason(code)
      return unless code

      if MESSAGES.key?(code)
        { code:, message: MESSAGES.fetch(code) }
      else
        { code: "permanent_failure", message: MESSAGES.fetch("permanent_failure") }
      end
    end
  end
end
