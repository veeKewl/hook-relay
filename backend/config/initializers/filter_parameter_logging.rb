# Be sure to restart your server when you modify this file.

# Configure parameters to be partially matched (e.g. passw matches password) and filtered from the log file.
# Use this to limit dissemination of sensitive information.
# See the ActiveSupport::ParameterFilter documentation for supported notations and behaviors.
Rails.application.config.filter_parameters += [
  :passw, :email, :secret, :token, :_key, :crypt, :salt, :certificate, :otp, :ssn, :cvv, :cvc,
  # ApplicationApiKey's hash (specs/003-event-ingestion-delivery research.md §9) — not already
  # covered by :secret/:_key/:salt above.
  :key_digest, :destination_url, :payload, :canonical_digest, :authorization, :cookie, :csrf, /private[-_]proxy/i
]
