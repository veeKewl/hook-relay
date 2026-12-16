# 0003 — Signed webhooks through one destination-safety boundary

Use the existing timestamped HMAC-SHA256 contract over exact request bytes and a per-endpoint secret. Keep application bearer keys salted and hashed and reveal them only at issuance. Use the shared outbound client on every attempt. It validates public HTTPS and the connected peer, verifies TLS, pins the approved address, bounds time and response capture, and denies redirects.

The receiver verifies freshness and signature before processing. Registration-time checks alone cannot establish the peer used later. Reapply policy on retries and manual replays. Production diagnostic storage excludes raw receiver bodies. Keep test traffic stubbed or confined to the controlled rehearsal receiver.
