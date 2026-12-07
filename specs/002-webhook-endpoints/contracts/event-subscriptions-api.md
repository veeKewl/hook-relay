# API Contract: Event Subscriptions

`/api/v1/endpoints/:endpoint_id/event_subscriptions` — same workspace
authentication, envelope, and error shape as `endpoints-api.md`.
`:endpoint_id` not existing, or belonging to a different workspace, yields
the same `404 not_found` as `GET /api/v1/endpoints/{id}` on every action
below, before any subscription data is touched.

## Common shape

**EventSubscription object**:

```json
{ "id": "3f9a7c1a-....", "event_type": "order.created", "created_at": "2026-11-30T12:00:00Z" }
```

---

## `POST /api/v1/endpoints/:endpoint_id/event_subscriptions`

Add one event-type subscription to an endpoint (FR-014, FR-015; User Story 2
scenarios 1, 3).

**Request**: `{ "event_type": "order.updated" }`

**201** → the created EventSubscription object.

**404** (`not_found`): per above.

**422** (`validation_failed`): `event_type` is not a member of
`EventType::CATALOG`, or is not currently in the owning application's
supported event types (FR-014; User Story 1 scenario 4 applies identically
here) — error details name the specific reason.

**200**, informational, when the endpoint is already subscribed to that
exact `event_type`: `{ "data": {"...": "the existing EventSubscription object"}, "error": { "code": "already_subscribed", "message": "Already subscribed to order.updated" } }` — the same non-destructive-no-op idiom as Phase 3's `already_archived` (FR-015; User Story 2 scenario 3).

---

## `DELETE /api/v1/endpoints/:endpoint_id/event_subscriptions/:id`

Remove one event-type subscription from an endpoint, by the subscription's
own id — not by event-type string (research.md §6) (FR-015; User Story 2
scenario 2).

**200** → `{ "data": { "id": "...", "deleted": true } }`.

**404** (`not_found`): the endpoint doesn't exist/belongs to a different
workspace, **or** `:id` is not a subscription on that endpoint — identical
response in both cases.

Removing a subscription never deletes or alters the event type itself
(`EventType::CATALOG` is immutable in this feature) — only the one
`(endpoint, event_type)` pairing.
