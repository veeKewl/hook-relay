# HookRelay integration API

Each endpoint below is under an explicit REST version. See the [route inventory](security/route-inventory.md) for scope and the [router](../backend/config/routes.rb) for exact methods.

## Set up a subscribed endpoint privately

Connect through the private TLS operator tunnel and sign in as an operator of the application’s workspace. [Operator setup and credential lifecycle](security/operator-access.md)

1. In **Applications**, create or select the application. In **Endpoints**, register an approved public HTTPS destination, enable it, and subscribe to an event type supported by the application. The API equivalents are `POST /api/v1/applications`, `POST /api/v1/endpoints`, and `POST /api/v1/endpoints/:endpoint_id/event_subscriptions`. Obtain a session-bound CSRF token before private mutations. Use your authenticated same-origin session and current workspace.
2. Keep the endpoint signing secret shown on registration in the receiver’s secret store. Rotate through the private endpoint action when required. Keep the registration response and signing secret private.
3. Issue an application key from **API Keys** or with `POST /api/v1/applications/:application_id/api_keys`. Save it once for the publisher. Rotate by issuing a new key, switching the publisher, then revoking its predecessor.

## Publish

Send an object with `type` and object-valued `data` to `POST /api/v1/events` on the HTTPS ingestion hostname. The bearer key identifies the application. `Idempotency-Key` is optional and scoped to that application. Keep the entire body under the 256 KiB ingress limit.

```bash
printf '%s\n' '{"type":"task.completed","data":{"example":true}}' > /tmp/hookrelay-example.json
./examples/webhook-integration.sh "$INGEST_ORIGIN" "$APP_KEY_FILE" demo-event-001 /tmp/hookrelay-example.json
```

An accepted request returns HTTP 202 and the original event ID after the event and matching delivery work are durable. An equivalent repeat within 90 days returns the same ID with no new sends. A different event type or payload for the same key returns 409. After eligible stored payloads expire, a verified equivalent request can still receive the compatible v1 response from its own submitted payload. Reusing a key after expiry can create new work. Older events remain retrievable according to the documented retention policy and read version.

Invalid or revoked keys receive 401. Archived applications receive 403. Invalid JSON receives 400, oversized bodies receive 413, syntactically valid invalid events receive 422, and limits can return 429 with guidance. When a required admission dependency is unavailable, retry a 503 using the same idempotency key. A key cannot operate on another application or authenticate private management.

## Receive and verify

Use the `X-HookRelay-Timestamp`, `X-HookRelay-Signature-Version` and `X-HookRelay-Signature` headers. HookRelay v1 signs the decimal timestamp, a dot, and the exact request bytes with HMAC-SHA256 and the current per-endpoint secret. Apply a freshness window before processing and compare signatures in constant time. The [Ruby example](../examples/webhook_receiver.rb) accepts the exact bytes and returns a verification result.

Retries use bounded exponential backoff and applicable Retry-After guidance. An authorized manual replay of an eligible terminal failure retains the original logical delivery ID and creates at most one new attempt per accepted replay. A receiver can see the same logical delivery more than once. Make processing idempotent with the stable `X-HookRelay-Delivery-Id` and account for unknown outcomes when an acknowledgment is lost.
