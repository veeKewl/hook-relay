# Contract — Publishing and Delivery History

This contract defines v1 event behavior and v2 delivery history. It builds on the existing [events API](../../003-event-ingestion-delivery/contracts/events-api.md) and [deliveries API](../../003-event-ingestion-delivery/contracts/deliveries-api.md).

## Publish

| Route | Authorization |
| --- | --- |
| `POST /api/v1/events` | `Authorization: Bearer <application key>`. The key identifies the application. IDs in the JSON or query cannot change the source |
| `POST /api/v1/applications/:application_id/events` | `X-Workspace-Token`. Resolve the path ID inside the authenticated workspace. Request data cannot override the path |

Both routes accept an object of this form. Object data can be empty. Event type must be available to the application for a new event.

```json
{
  "type": "task.completed",
  "data": {
    "task_id": 123,
    "title": "Synthetic delivery check",
    "status": "DONE"
  }
}
```

Validate the actual request size through 262,144 bytes, including chunked requests and requests with no declared length. Parse only the body. Reject missing, null, or non-object `data` and non-string or unsupported `type`. The optional `Idempotency-Key` is an opaque, case-sensitive header value of 1–255 bytes with no control characters and at least one non-whitespace character. Preserve the accepted key value after normal HTTP header parsing.

For structurally valid requests with a key already accepted by the same application, compare type and parsed JSON data and return the original event if equivalent. Ignore JSON object property order and preserve array order. This applies across the two publish paths and different valid keys for the same application. Current authorization and archive checks still apply. Configure subscriptions and supported types for new publications without changing existing events' delivery membership.

### Outcomes

| HTTP | Result |
| --- | --- |
| 202 | Existing `{ "data": <Event> }` envelope with event ID, original acceptance time, application ID, event type, payload, idempotency key, and delivery summaries. A repeat can show updated status for its original summaries. Zero subscribers yields an empty array. Successful acceptance does not depend on Redis |
| 400 | `invalid_json` for malformed JSON or encoding, in the existing structured error envelope |
| 401 | Existing generic auth error for missing, invalid or revoked credentials, independent of application existence |
| 403 | Existing archived-application error for an otherwise authorized publish |
| 404 | Existing not-found error for unknown or foreign dashboard application IDs |
| 409 | Existing `idempotency_key_conflict` for a structurally valid request with a changed type or payload on an accepted key |
| 413 | Existing `payload_too_large` body limit error |
| 422 | Existing `validation_failed` for well-formed JSON missing valid required fields, unsupported type on a new event, invalid idempotency key, or a non-object root |

Keep the `{ "error": { "code": "...", "message": "..." } }` contract with optional safe field details. Authentication and explicit workspace target resolution precede publish validation responses. A rejected body does not create an event, deliveries, or a consumed key.

## Read and inspect

- `GET /api/v1/events` and `GET /api/v1/events/:id` retain workspace authorization, current filters/cursors, event JSON and embedded delivery summaries. Publisher-provided JSON is visible to authorized workspace readers as submitted data. It is excluded from logs and delivery diagnostics.
- Event detail also includes `payload_json`, a serialized JSON string that preserves numeric precision for display. The existing `payload` field remains a JSON object.
- `GET /api/v2/deliveries` and `GET /api/v2/deliveries/:id` preserve workspace authorization, filters/cursors, stable IDs and attempt history. Foreign or missing direct resource lookups get the same 404. An external application key does not authorize these routes.
- Keep `pending`, `processing`, `delivered`, and `failed`. Keep existing timestamps, actual HTTP status or null, measured duration or null, and outcome or null. Add `request_started_at` as a nullable time and accept its absence when reading a legacy response. `interrupted` means the external outcome is unknown. Add `invalid_response` for malformed HTTP.
- V2 delivery and attempt records expose `destination_origin` as scheme, hostname and optional port or null if the stored URL cannot be safely parsed. The exact stored path, query and user info never appear in delivery diagnostics. The authorized endpoint configuration contract continues to manage the configured URL.
- V2 omits both `destination_url` and `response_excerpt` in lists and detail, including for legacy attempts. Safe, fixed failure labels and categories are used for display. Response codes are never fabricated.
- In a foreground tab, visible delivery data refreshes within five seconds after terminal persistence in a healthy development stack. The lists, detail panels and embedded summaries use validated real responses. A status filter may remove a row when its status changes. The publish dialog confirms event acceptance, including no-subscriber events.

## V1 history transition

Deploy v2 delivery reads and migrate the dashboard and known consumers before retiring v1 delivery history. Preserve the [existing v1 field semantics](../../003-event-ingestion-delivery/contracts/deliveries-api.md) for supported clients during this private migration window. At the Phase 5 privacy cutover, retire only `GET /api/v1/deliveries` and `GET /api/v1/deliveries/:id` and stop recording raw receiver excerpts for new attempts. The retired routes return a structured `410 Gone` with error code `delivery_history_retired` after workspace authentication and never serialize history. Announce the cutover with the v2 migration instructions. V1 event, publish, endpoint and key routes remain available.
