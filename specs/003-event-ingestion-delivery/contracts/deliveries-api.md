# API Contract: Deliveries

`/api/v1/deliveries` — workspace authentication only (`X-Workspace-Token`),
read-only (FR-039; User Story 7 Scenarios 3, 5). There is no way to create,
edit, or manually trigger a delivery through this API — delivery records
are created exclusively by `Events::Publisher` as a side effect of
publishing (contracts/events-api.md), consistent with "no manual/bulk
replay" being out of scope for this phase.

## Common shapes

**Delivery object** (standard read):

```json
{
  "id": "9c2a1e4e-....",
  "event_id": "3b1e7a2c-....",
  "webhook_endpoint_id": "5b2e8d4f-....",
  "application_id": "6b1f2e2e-....",
  "status": "delivered",
  "destination_url": "https://example.com/hooks/hookrelay",
  "attempts": [
    {
      "id": "1a2b3c4d-....",
      "attempt_number": 1,
      "destination_url": "https://example.com/hooks/hookrelay",
      "outcome": "delivered",
      "http_status": 200,
      "duration_ms": 184,
      "error_category": null,
      "started_at": "2026-12-07T12:00:01Z",
      "completed_at": "2026-12-07T12:00:01Z"
    }
  ],
  "created_at": "2026-12-07T12:00:00Z",
  "updated_at": "2026-12-07T12:00:01Z"
}
```

`attempts` is always present and ordered by `attempt_number` ascending;
normally one element, up to two (spec FR-021, data-model.md). An in-flight
attempt (`"processing"`) appears with `outcome: null`, `completed_at: null`.
`response_excerpt` is intentionally **not** included in this standard
object (it can carry arbitrary destination-controlled text) — it is only
returned by the single-delivery detail endpoint below, still bounded and
truncated per data-model.md.

## `GET /api/v1/deliveries` — list deliveries

**Query params**:

| Param | Type | Default | Notes |
|---|---|---|---|
| `application_id` | uuid | — | Exact match |
| `event_id` | uuid | — | Exact match — used by the Event detail view's embedded delivery list when more detail than the summary is needed |
| `webhook_endpoint_id` | uuid | — | Exact match |
| `status` | `pending` \| `processing` \| `delivered` \| `failed` | — | Omit = all statuses (unlike Applications/Endpoints, there is no "default to active" concept here — every delivery is informational, not itself archivable) |
| `cursor` | string | — | Opaque |
| `limit` | integer | 25 | Max 100 |

**200 response**: `{ "data": [ {"...": "Delivery object"} ], "meta": { "next_cursor": ..., "limit": 25 } }`, newest-first by `created_at`.

## `GET /api/v1/deliveries/:id` — delivery detail

(User Story 7 Scenario 3: HTTP response status, timing, failure reason;
User Story 7 Scenario 3's live-update requirement is a frontend polling
concern — `features/deliveries/queries.ts`'s `useQuery` with
`refetchInterval` while `status` is non-terminal, not a different response
shape here.)

**200 response**: `{ "data": { "...": "Delivery object, with attempts[].response_excerpt included" } }`.

```json
{
  "data": {
    "...": "as above, plus:",
    "attempts": [
      {
        "...": "as above, plus:",
        "response_excerpt": "{\"received\":true}"
      }
    ]
  }
}
```

A failed attempt's `error_category` is always one of the enum values in
data-model.md (`http_error`, `redirect_not_followed`, `timeout`,
`connection_failed`, `dns_failure`, `tls_error`, `unsafe_destination`,
`secret_needs_rotation`, `interrupted`) — the frontend maps each to a
specific, human-readable message (User Story 7 Scenario 3's "specific,
readable failure reason"), never a generic "delivery failed."

**404** — delivery does not exist, or belongs to a different workspace.
