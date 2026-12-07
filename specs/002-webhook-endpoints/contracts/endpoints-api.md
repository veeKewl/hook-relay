# API Contract: Webhook Endpoints

`/api/v1/endpoints` — all endpoints require the same workspace authentication
as Phase 3 (header `X-Workspace-Token: <token>`). Missing or invalid token →
`401` on every endpoint below, before any endpoint data is touched. All
requests/responses are `application/json`. Error shape, status codes, and
the `{"error": {...}}` envelope are unchanged from
`specs/001-application-management/contracts/applications-api.md`.

## Common shapes

**WebhookEndpoint object** (standard read — note: no secret value):

```json
{
  "id": "9c2a1e4e-....",
  "application_id": "6b1f2e2e-....",
  "name": "Primary Webhook",
  "destination_url": "https://example.com/hooks/hookrelay",
  "description": "Main receiver for order events",
  "status": "active",
  "signing_secret_prefix": "whsec_a1b2c3d4",
  "secret_rotated_at": "2026-11-30T12:00:00Z",
  "subscribed_event_types": [
    { "id": "3f9a7c1a-....", "event_type": "order.created" },
    { "id": "5b2e8d4f-....", "event_type": "order.updated" }
  ],
  "created_at": "2026-11-30T12:00:00Z",
  "updated_at": "2026-11-30T12:00:00Z"
}
```

`subscribed_event_types` carries each subscription's own `id` (not just its event
type string) because removing one requires addressing it by id, never by
event-type string (research.md §6; `event-subscriptions-api.md`).

**WebhookEndpoint object, creation/rotation response only** (carries the
one-time plaintext secret — see `contracts/`'s note on FR-008/FR-011):

```json
{
  "id": "9c2a1e4e-....",
  "application_id": "6b1f2e2e-....",
  "name": "Primary Webhook",
  "destination_url": "https://example.com/hooks/hookrelay",
  "description": "Main receiver for order events",
  "status": "active",
  "signing_secret": "whsec_a1b2c3d4e5f6...(48 hex chars)",
  "signing_secret_prefix": "whsec_a1b2c3d4",
  "secret_rotated_at": "2026-11-30T12:00:00Z",
  "subscribed_event_types": [],
  "created_at": "2026-11-30T12:00:00Z",
  "updated_at": "2026-11-30T12:00:00Z"
}
```

`signing_secret` appears **only** in the `POST /api/v1/endpoints` and
`POST /api/v1/endpoints/:id/rotate_secret` responses, never on
index/show/update (FR-009).

---

## `GET /api/v1/endpoints`

List endpoints in the caller's workspace, across all of its applications
(FR-017–FR-019; User Story 3).

**Query params**:

| Param | Type | Default | Notes |
|---|---|---|---|
| `q` | string | — | Case-insensitive partial match on `name` |
| `application_id` | uuid | — | Exact match; filters to one application (also used by the application detail view, FR-026) |
| `status` | `active` \| `disabled` \| `archived` | `active` | Omit to mean "active"; not a combined "all" (same convention as Phase 3's Application list) |
| `cursor` | string | — | Opaque, from a previous response's `meta.next_cursor` |
| `limit` | integer | 25 | Max 100 |

**200 response**: `{ "data": [ {"...": "WebhookEndpoint object"} ], "meta": { "next_cursor": ..., "limit": 25 } }` — identical envelope shape to `GET /api/v1/applications` (shared `CursorPaginatable` concern, research.md §7).

An `application_id` belonging to a different workspace, or that does not
exist, yields an **empty** `data: []` list (not a 404) — this is a filter on
an already-workspace-scoped collection, not a direct resource lookup.

---

## `POST /api/v1/endpoints`

Register a new endpoint (FR-001–FR-008; User Story 1).

**Request**:

```json
{
  "application_id": "6b1f2e2e-....",
  "name": "Primary Webhook",
  "destination_url": "https://example.com/hooks/hookrelay",
  "description": "Main receiver for order events",
  "status": "active",
  "event_types": ["order.created", "order.updated"]
}
```

`description` and `status` are optional (`status` defaults to `active`).
`event_types` is optional (defaults to `[]`, i.e. no initial subscriptions —
User Story 1 allows creating with zero subscriptions); each entry is
validated exactly as `POST .../event_subscriptions` would (FR-014) and the
whole request is rejected atomically (no endpoint is created with only some
of its requested subscriptions) if any entry is invalid.

**201** → the created WebhookEndpoint object, including the one-time
`signing_secret` (FR-008).

**404** (`not_found`) when `application_id` does not exist or belongs to a
different workspace — identical to a true nonexistent id (FR-007).

**422** (`validation_failed`) when `name` or `destination_url` fail
validation (User Story 1 scenarios 2–3), or any `event_types` entry is not
currently supported by the application (User Story 1 scenario 4; FR-014).

---

## `GET /api/v1/endpoints/{id}`

View a single endpoint's full details (FR-020; User Story 3).

**200** → the WebhookEndpoint object (works for any status — the object's
`status` field tells the caller which; works for an endpoint whose
application is archived too, per FR-024's "endpoint data isn't altered").

**404** (`not_found`): id doesn't exist or belongs to a different workspace
(via its owning application) — identical response either way.

---

## `PATCH /api/v1/endpoints/{id}`

Edit an endpoint's configuration, including its status, regardless of its
current status (FR-021–FR-023; User Story 3; Clarifications).

**Request**: any subset of
`{ "name", "destination_url", "description", "status" }`.
`application_id` is **not** editable (moving an endpoint to a different
application is not a capability in this feature).

**200** → the updated WebhookEndpoint object (`updated_at` advances;
`id`, `application_id`, `signing_secret_prefix`, and `secret_rotated_at`
unchanged by this action).

**404** (`not_found`): per FR-007.

**422** (`validation_failed`): same field rules as create. There is no
"must be active/restored first" rejection for any status value — any
`status` transition is accepted if the request is otherwise valid
(Clarifications).

---

## `POST /api/v1/endpoints/{id}/rotate_secret`

Rotate an endpoint's signing secret (FR-010; User Story 4).

**200** → the WebhookEndpoint object with a freshly generated
`signing_secret` (one-time, as on create), a new `signing_secret_prefix`,
and `secret_rotated_at` updated to now. The previous secret's hash is
overwritten in the same operation — it stops verifying immediately (no
grace period; spec Assumptions).

**404** (`not_found`): per FR-007. Permitted regardless of the endpoint's
current status (Clarifications).
