# Contract: Outbound Webhook Delivery

This is the contract HookRelay's own outbound HTTP requests make against a
receiver's `destination_url` — the thing `dev-webhook-receiver/receiver.rb`
(User Story 8) and the Documentation page's verification example
(FR-030) both implement against. It is **not** a `/api/v1/...` route; it is
what a third party, not HookRelay's own frontend, receives.

## Request

```http
POST <destination_url> HTTP/1.1
Content-Type: application/json
X-HookRelay-Event-Id: 3b1e7a2c-....
X-HookRelay-Delivery-Id: 9c2a1e4e-....
X-HookRelay-Attempt: 1
X-HookRelay-Event-Type: order.created
X-HookRelay-Timestamp: 1765113600
X-HookRelay-Signature-Version: v1
X-HookRelay-Signature: 3f8a9b2c...(64 hex chars, HMAC-SHA256)

{"type":"order.created","data":{"order_id":"ord_1234","amount":4999,"currency":"usd"}}
```

- `X-HookRelay-Event-Id` / `-Delivery-Id`: the `Event`'s own id and the
  **`Delivery`'s own id** (data-model.md) — deliberately *not* the
  per-attempt `DeliveryAttempt` id, specifically so a recovery attempt
  (data-model.md's "may have a second" case) sends the *same*
  `X-HookRelay-Delivery-Id` as the original attempt did — that is what lets
  a receiver dedupe a genuinely duplicate delivery (FR-055); if the attempt
  id were sent instead, the one case this header exists to cover (a
  recovered, possibly-already-delivered attempt) would be the one case
  where it failed to match.
- `X-HookRelay-Attempt`: the attempt number (1, or 2 for a recovery
  attempt) — diagnostic only, not a dedup key.
- `X-HookRelay-Timestamp`: Unix seconds, the exact value signed (below).
- `X-HookRelay-Signature-Version`: `v1` — bump this header's value, never
  silently change the signing scheme in place, should it ever need to
  change.
- Request body bytes are exactly the JSON shown to the publisher in
  `events-api.md`'s request (`{"type": ..., "data": ...}`), re-serialized
  once and signed as those exact bytes — never re-encoded or reformatted
  between signing and sending (FR-026's "exact raw bytes").
- Never auto-follows a redirect; never retries beyond the one bounded
  recovery attempt in data-model.md; connect timeout 5s, total-request
  timeout 10s (research.md §8).

## Signature scheme `v1`

**Canonical signed string**:

```text
<X-HookRelay-Timestamp>.<raw request body bytes>
```

(a literal `.` joins the two — the same canonical-string shape used by
Stripe's and GitHub's own webhook signatures, chosen specifically so it is
already a familiar, well-reviewed pattern for integrators, not a novel
format).

**Signature**: `HMAC-SHA256(key: endpoint's current signing secret, message: canonical signed string)`, hex-encoded, sent as `X-HookRelay-Signature`.

**Verification (reference, Ruby — identical logic in `dev-webhook-receiver/receiver.rb` and the Documentation page)**:

```ruby
require "openssl"

def verify_hookrelay_signature(secret:, timestamp:, raw_body:, signature:, tolerance_seconds: 300)
  return false if signature.nil? || timestamp.nil?
  return false if (Time.now.to_i - timestamp.to_i).abs > tolerance_seconds

  canonical = "#{timestamp}.#{raw_body}"
  expected = OpenSSL::HMAC.hexdigest("SHA256", secret, canonical)

  # `secure_compare` (unlike `fixed_length_secure_compare`) tolerates a
  # length mismatch instead of raising — required here since `signature`
  # is attacker-controlled input and may not even be 64 hex characters.
  OpenSSL.secure_compare(expected, signature)
end
```

**Verification-window guidance (FR-028)**: a receiver MUST reject a request
whose `X-HookRelay-Timestamp` is more than 300 seconds (5 minutes) old,
*even if the signature is otherwise valid* — this bounds how long a
captured request could be replayed. HookRelay itself does not enforce this
(it has no way to know a receiver's clock), it only documents it.

**Secret rotation mid-flight (FR-031, spec US5-S5)**: a `Delivery` created
before a rotation but actually sent after it is signed with the endpoint's
*then-current* secret (never a value captured at delivery-record creation
time) — a receiver that has not yet updated its own stored secret will see
verification fail for a brief window after it rotates on its own end; this
is expected and documented, not a bug.

## Example: `curl`-equivalent a receiver might get

This example's signature is a **real, computed** HMAC-SHA256 — not a
placeholder — for the example secret `whsec_examplesecretvalue1234567890`
over this exact timestamp and body, using the canonical string above; a
reader can reproduce it with
`OpenSSL::HMAC.hexdigest("SHA256", "whsec_examplesecretvalue1234567890", "1765113600.{\"type\":\"order.created\",\"data\":{\"order_id\":\"ord_1234\",\"amount\":4999,\"currency\":\"usd\"}}")`
and get exactly the value below (SC-007's "get a correct result on the
first attempt"). That reproduction checks only `verify_hookrelay_signature`'s
HMAC comparison — calling the full function as written above, with
`Time.now` as it actually runs later than this document was written, will
correctly return `false`, because this fixed example timestamp is long
past the 300-second tolerance window; that is the function working
correctly, not a broken example (pass the HMAC-only portion, or a
near-`Time.now` timestamp of your own, to see a `true` result end to
end).

```http
POST /webhooks/hookrelay HTTP/1.1
Host: example.com
Content-Type: application/json
X-HookRelay-Event-Id: 3b1e7a2c-4f5d-4e1a-9c3b-2a1e4e9c2a1e
X-HookRelay-Delivery-Id: 9c2a1e4e-5b2e-4d8f-8e4a-1a2b3c4d5e6f
X-HookRelay-Attempt: 1
X-HookRelay-Event-Type: order.created
X-HookRelay-Timestamp: 1765113600
X-HookRelay-Signature-Version: v1
X-HookRelay-Signature: 71de4e1e1862d4069b05f61610cb3581d3e24623888de90718aa540328717b93

{"type":"order.created","data":{"order_id":"ord_1234","amount":4999,"currency":"usd"}}
```

This exact example (with a real, working secret) is what
`dev-webhook-receiver/` actually sends to itself through the running
pipeline in `e2e/event-delivery.spec.ts` (research.md §10), and what the
Documentation page's updated example (FR-030) shows statically.
