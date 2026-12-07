# Quickstart: Event Ingestion & Asynchronous Webhook Delivery

Validation guide for this feature once implemented. Assumes the same local
setup as prior phases' quickstarts (backend + frontend + Sidekiq running, a
seeded workspace token available as `$WORKSPACE_TOKEN`), plus this
feature's own migrations applied (`bin/rails db:migrate`: `events`,
`deliveries`, `delivery_attempts`, `application_api_keys`, and the new
`signing_secret_ciphertext` column on `webhook_endpoints`) and Active
Record Encryption keys generated (`bin/rails db:encryption:init`, once per
environment — research.md §4).

## Prerequisites

- An existing active application (`$APPLICATION_ID`) with at least one
  webhook endpoint subscribed to `order.created`
  (`specs/002-webhook-endpoints/quickstart.md`, steps 2–4).
- That endpoint's signing secret **rotated at least once** after this
  feature's migration runs — a Phase-4-era endpoint has no usable secret
  until rotated (spec Clarification Q2, FR-031):

  ```bash
  curl -s -X POST http://localhost:3000/api/v1/endpoints/$ENDPOINT_ID/rotate_secret \
    -H "X-Workspace-Token: $WORKSPACE_TOKEN"
  ```

  Save the returned `signing_secret` as `$ENDPOINT_SECRET`.

## 1. Create an application API key

```bash
curl -s -X POST http://localhost:3000/api/v1/applications/$APPLICATION_ID/api_keys \
  -H "X-Workspace-Token: $WORKSPACE_TOKEN" -H "Content-Type: application/json" \
  -d '{"label":"Quickstart key"}'
# Expect: 201, { "data": { "api_key": "hr_live_...", "display_prefix": "hr_live_...", ... } }
```

Save the returned `api_key` as `$APP_API_KEY`. Fetching the key list
afterward (`GET /api/v1/applications/$APPLICATION_ID/api_keys`) must show
the label/prefix but never `api_key` again.

Validates FR-049–FR-051.

## 2. Publish an event and watch it accepted immediately

```bash
time curl -s -i -X POST http://localhost:3000/api/v1/events \
  -H "Authorization: Bearer $APP_API_KEY" -H "Content-Type: application/json" \
  -d '{"type":"order.created","data":{"order_id":"ord_1234","amount":4999,"currency":"usd"}}'
# Expect: 202, Event object, in well under 500ms (SC-001) — regardless of
# whether the subscribed endpoint's destination is slow or unreachable.
```

Save the returned `id` as `$EVENT_ID`.

Validates FR-001, FR-002, FR-011, SC-001.

## 3. Idempotency: safe replay vs. conflict

```bash
curl -s -X POST http://localhost:3000/api/v1/events \
  -H "Authorization: Bearer $APP_API_KEY" -H "Idempotency-Key: qs-key-1" -H "Content-Type: application/json" \
  -d '{"type":"order.created","data":{"order_id":"A"}}'
# Expect: 202, a new event

curl -s -X POST http://localhost:3000/api/v1/events \
  -H "Authorization: Bearer $APP_API_KEY" -H "Idempotency-Key: qs-key-1" -H "Content-Type: application/json" \
  -d '{"type":"order.created","data":{"order_id":"A"}}'
# Expect: 202, the SAME event id as above (no duplicate created)

curl -s -i -X POST http://localhost:3000/api/v1/events \
  -H "Authorization: Bearer $APP_API_KEY" -H "Idempotency-Key: qs-key-1" -H "Content-Type: application/json" \
  -d '{"type":"order.created","data":{"order_id":"DIFFERENT"}}'
# Expect: 409 Conflict
```

Validates FR-008–FR-010, SC-002.

## 4. Watch the delivery actually happen

```bash
sleep 2
curl -s "http://localhost:3000/api/v1/deliveries?event_id=$EVENT_ID" -H "X-Workspace-Token: $WORKSPACE_TOKEN"
# Expect: 1 Delivery for $ENDPOINT_ID, status "delivered" (or "failed" if
# your endpoint's destination_url isn't actually reachable — see step 6
# for a guaranteed-success path using the local receiver), with one
# DeliveryAttempt showing an http_status and duration_ms.
```

Validates FR-012–FR-015, FR-021–FR-025, FR-032–FR-035, SC-003, SC-009.

## 5. Zero-subscriber publish is not a failure

```bash
curl -s -i -X POST http://localhost:3000/api/v1/events \
  -H "Authorization: Bearer $APP_API_KEY" -H "Content-Type: application/json" \
  -d '{"type":"customer.created","data":{}}'
# Expect: 202 (not an error), then GET /api/v1/deliveries?event_id=... → []
```

Validates FR-014, User Story 2 Scenario 3.

## 6. Full pipeline against the local test receiver, with real signature verification

This section assumes the Rails backend itself is running locally (not via
`docker compose up`), as the rest of this guide's `localhost:3000` calls
do — the receiver's own port is published to the host specifically so it
is reachable either way (research.md §10). If your backend instead runs
*inside* `docker compose up`, use `http://dev-webhook-receiver:4567/` as
the `destination_url` below instead of `http://localhost:4567/`, and
`http://localhost:3001` in place of `http://localhost:3000` for every API
call in this guide (`compose.yaml`'s published backend port).

```bash
docker compose --profile dev up -d dev-webhook-receiver
curl -s -X POST http://localhost:4567/_control/respond_with -d '{"status":200}'

curl -s -X POST http://localhost:3000/api/v1/endpoints \
  -H "X-Workspace-Token: $WORKSPACE_TOKEN" -H "Content-Type: application/json" \
  -d "{\"application_id\":\"$APPLICATION_ID\",\"name\":\"Local Receiver\",\"destination_url\":\"http://localhost:4567/\",\"event_types\":[\"order.created\"]}"
# Expect: 201 — this destination would normally be rejected (private,
# non-HTTPS); it is accepted ONLY because it matches the development
# allow-list (FR-044) and the backend is running with RAILS_ENV=development.
```

Hand the endpoint's `signing_secret` from that response to the receiver
exactly as a real external integrator would receive and configure it — no
restart needed, since the receiver learns it live:

```bash
curl -s -X POST http://localhost:4567/_control/secret -d "{\"secret\":\"$SIGNING_SECRET_FROM_ABOVE\"}"

curl -s -X POST http://localhost:3000/api/v1/events \
  -H "Authorization: Bearer $APP_API_KEY" -H "Content-Type: application/json" \
  -d '{"type":"order.created","data":{"order_id":"ord_9999"}}'

sleep 2
curl -s http://localhost:4567/_control/last
# Expect: the captured request's headers/body, "signature_valid": true
```

Validates US4 (all paths), US5 (all scenarios), US8 (all scenarios),
FR-022–FR-030, FR-043–FR-047, SC-005, SC-006, SC-007. This is also exactly
what `e2e/event-delivery.spec.ts` automates (research.md §10) — the one
test in this feature that makes a real outbound HTTP call.

## 7. SSRF rejection at delivery time (not only registration time)

```bash
curl -s -i -X POST http://localhost:3000/api/v1/endpoints \
  -H "X-Workspace-Token: $WORKSPACE_TOKEN" -H "Content-Type: application/json" \
  -d "{\"application_id\":\"$APPLICATION_ID\",\"name\":\"Unsafe\",\"destination_url\":\"https://169.254.169.254/\",\"event_types\":[\"order.created\"]}"
# Expect: 422 at registration time already (Phase 4 behavior, unchanged)
```

To validate the *delivery-time* re-check specifically (FR-045/FR-046)
rather than only the registration-time check, `quickstart` cannot safely
demonstrate a DNS-rebinding attack with `curl` alone — this is covered by
`spec/services/deliveries/safe_request_client_spec.rb`'s stubbed-DNS test
suite (quickstart's job is end-to-end manual sanity, not security
regression coverage).

## 8. Frontend: real Events, Deliveries, and API Keys

```bash
open http://localhost:5173/events
# Expect: the event from step 2 and its payload; no more simulated data.

open http://localhost:5173/deliveries
# Expect: the delivery from step 4; opening its detail view updates its
# status live if it's still "processing" (SC-008), without a manual refresh.

open http://localhost:5173/api-keys
# Expect: the key from step 1, by label and prefix; creating a new one
# here shows its plaintext value exactly once in the dialog.

open http://localhost:5173/failed-deliveries
open http://localhost:5173
# Expect: BOTH still visibly labeled as showing demo data (FR-042) —
# unaffected by everything above.
```

Validates FR-038–FR-042, FR-054, SC-008, SC-010.
