# API Contract: Events

Three distinct authentication contexts touch events, split across **three**
controllers (plan.md Project Structure) specifically because
`AuthenticatesWorkspace`'s `before_action` applies to every action on a
controller that includes it — it cannot be mixed with API-key auth on a
different action of the *same* controller, so ingestion gets its own
dedicated controller rather than sharing one with the read actions:

- `POST /api/v1/events` — **application API key** auth only (`Authorization:
  Bearer hr_live_...`), routed to a dedicated
  `Api::V1::EventIngestionController#create`
  (`post "events", to: "event_ingestion#create"`, not a member of
  `resources :events`). No `X-Workspace-Token` accepted here, and this
  controller does **not** include `AuthenticatesWorkspace` at all — only
  the new `AuthenticatesApplicationApiKey` concern.
- `GET /api/v1/events`, `GET /api/v1/events/:id` — **workspace token** auth
  (`X-Workspace-Token`), `Api::V1::EventsController` (`resources :events,
  only: %i[index show]`, `include AuthenticatesWorkspace`) — reads are
  workspace-scoped across every application, matching every other list
  endpoint's convention.
- `POST /api/v1/applications/:application_id/events` — **workspace token**
  auth (`Api::V1::Applications::EventsController#create`,
  `include AuthenticatesWorkspace`) — the dashboard's own "publish test
  event" action (FR-040), where the user explicitly picks the application
  in the UI.

All three controllers' `create`/`#call` paths route through the identical
`Events::Publisher` service object (plan.md) — only how each one resolves
"the application" differs: `EventIngestionController` takes it from
`Current.application` (set by `AuthenticatesApplicationApiKey`);
`Applications::EventsController` takes it from
`Current.workspace.applications.find(params[:application_id])`.

All requests/responses are `application/json`. Error shape, status codes,
and the `{"error": {...}}` envelope are unchanged from prior phases.

## Common shapes

**Event object** (standard read):

```json
{
  "id": "3b1e7a2c-....",
  "application_id": "6b1f2e2e-....",
  "event_type": "order.created",
  "payload": { "order_id": "ord_1234", "amount": 4999, "currency": "usd" },
  "idempotency_key": "client-generated-key-123",
  "created_at": "2026-12-07T12:00:00Z",
  "deliveries": [
    {
      "id": "9c2a1e4e-....",
      "webhook_endpoint_id": "5b2e8d4f-....",
      "status": "delivered"
    }
  ]
}
```

`deliveries` is an embedded summary (id, endpoint id, current status only —
full detail is `GET /api/v1/deliveries/:id`); an empty array is a normal,
expected value (zero eligible subscribers, spec FR-014), never omitted or
replaced with an error indicator.

## `POST /api/v1/events` — publish an event

(FR-001–FR-011; User Story 1.)

**Headers**: `Authorization: Bearer <application API key>`.

**Request**:

```json
{
  "type": "order.created",
  "data": { "order_id": "ord_1234", "amount": 4999, "currency": "usd" }
}
```

Optional header: `Idempotency-Key: <client-chosen opaque string>`
(research.md §5 — not a body field, so the body shape matches the spec's
own example exactly).

**202 Accepted** (new event, or a matched idempotent replay — both return
the same shape; a replay's `created_at` is the *original* request's
timestamp, proving to the caller that nothing new was created):

```json
{ "data": { "...": "Event object" } }
```

**401 Unauthorized** — missing/malformed/unrecognized/revoked key. Response
body is identical regardless of which of those four is actually true
(FR-003):

```json
{ "error": { "code": "unauthenticated", "message": "Missing or invalid API key" } }
```

**403 Forbidden** — the key's own application is archived (FR-004):

```json
{ "error": { "code": "application_archived", "message": "This application is archived and cannot publish events" } }
```

**409 Conflict** — `Idempotency-Key` reused with a different `type`/`data`
than the original request (FR-010, research.md §5):

```json
{ "error": { "code": "idempotency_key_conflict", "message": "This idempotency key was already used with a different event type or payload" } }
```

**413 Payload Too Large** — request body exceeds 256 KB, rejected before
any JSON parsing is attempted (FR-007, research.md §11):

```json
{ "error": { "code": "payload_too_large", "message": "Request body exceeds the 256KB limit" } }
```

**422 Unprocessable Content** — unsupported/unrecognized `type` or missing
or non-object `data` (FR-005–FR-006):

```json
{ "error": { "code": "validation_failed", "message": "...", "details": { "type": ["is not a supported event type for this application"] } } }
```

## `POST /api/v1/applications/:application_id/events` — dashboard test-publish

(FR-040; User Story 7 Scenario 4.) Identical request/response shapes to
`POST /api/v1/events` above, with these differences:

- **Headers**: `X-Workspace-Token`, not an API key.
- `application_id` in the path is validated to belong to the authenticated
  workspace exactly like every other nested application route (FR-053's
  "respond as if it does not exist" convention) — not derived from a
  credential, since the dashboard explicitly lets the user pick it.
- No `Idempotency-Key` support is exposed in the dashboard's own publish
  form (the API already covers that use case); a header may still be sent
  and is honored identically if present, for contract consistency.

## `GET /api/v1/events` — list events

(FR-039; User Story 7 Scenario 1.) Workspace-scoped across every
application, mirroring `GET /api/v1/endpoints`'s conventions.

**Headers**: `X-Workspace-Token`.

**Query params**:

| Param | Type | Default | Notes |
|---|---|---|---|
| `application_id` | uuid | — | Exact match; filters to one application |
| `event_type` | string | — | Exact match |
| `cursor` | string | — | Opaque, from a previous response's `meta.next_cursor` |
| `limit` | integer | 25 | Max 100 |

**200 response**: `{ "data": [ {"...": "Event object"} ], "meta": { "next_cursor": ..., "limit": 25 } }`, newest-first.

## `GET /api/v1/events/:id` — event detail

(FR-039; User Story 7 Scenario 2.)

**Headers**: `X-Workspace-Token`.

**200 response**: `{ "data": { "...": "Event object" } }` (full `payload`,
full `deliveries` summary array, explicitly `[]` when there are none).

**404** — event does not exist, or belongs to a different workspace
(identical response in both cases, per Principle V).
