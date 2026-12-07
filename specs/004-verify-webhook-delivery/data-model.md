# Phase 5 Data Model

This is a delta to the [003 data model](../003-event-ingestion-delivery/data-model.md). Keep the existing UUIDs, tables and historical associations. PostgreSQL owns all durable state.

## Application, endpoint and subscription

- Keep `applications.workspace_id`, the application-key association, and the configured `supported_event_types` semantics. Null still means the full catalog. Add `task.completed` to the catalog without adding it to explicit application allowlists.
- Keep `webhook_endpoints.application_id`, active/disabled/archived status, nullable encrypted `signing_secret_ciphertext`, required `secret_rotated_at` set at creation and rotation, and existing one-time reveal. A legacy endpoint without a usable secret remains visible and requires rotation.
- Keep unique `event_subscriptions(webhook_endpoint_id, event_type)`. Match only active existing endpoints in the source application with the exact supported event type. Match using one database statement snapshot and store the selected destination on the delivery. Later configuration changes apply to newly matched events. Existing endpoint deletion restrictions preserve history.

## Event

| Field or constraint | Rule |
| --- | --- |
| `id`, `application_id`, `created_at` | Existing immutable event identity and acceptance time. Application foreign key required |
| `event_type`, `payload` | Supported string for a new event. Payload is a JSON object stored as JSONB. Validate before write and verify the object shape for direct database writes |
| `idempotency_key` | Optional and application-scoped. Preserve the partial unique index for non-null keys. Bound and validate new keys in both publish routes |
| Acceptance | Serialize against concurrent application archive and type changes. Persist the event and fan-out in one transaction. An equivalent replay returns the existing record and its original associated deliveries |

## Logical delivery

| Field or constraint | Rule |
| --- | --- |
| `id`, `event_id`, `webhook_endpoint_id`, `application_id` | Preserve one delivery per (event, endpoint). Add composite foreign keys `(application_id, event_id)` and `(application_id, webhook_endpoint_id)` referencing matching parent application plus ID |
| `destination_url` | Store the exact selected transport destination privately. Expose only safe origin as `destination_origin` in v2 delivery and attempt diagnostics |
| `status`, `created_at`, `updated_at` | Pending → Processing → Delivered or Failed, with Processing → Processing only for the bounded recovery claim. Touch `updated_at` on status or current-attempt change, including terminalization |
| `current_attempt_id`, `attempts_count`, `last_attempt_started_at` | Created/updated atomically with the corresponding attempt under the delivery row lock. Attempt counts are 0–2. A completion must match current attempt, Processing state and an open attempt |
| `last_enqueued_at` | Reuse as a database compare-and-set marker for dispatch suppression, not send authority. When safe to clear a failed enqueue, require its exact claim value to prevent clearing a newer reservation. Successful or ambiguous enqueues expire and may be redispatched |
| Invariants | Maintain existing non-null and uniqueness constraints. Add checks for supported delivery states and attempt-count bounds. Index pending scan by enqueue eligibility and stale Processing scan by last attempt start, after reviewing query plans |

## Attempt

| Field | Rule |
| --- | --- |
| `id`, `delivery_id`, `attempt_number`, `started_at` | Preserve the attempt primary key, required delivery reference and unique attempt number per delivery. Start time is claim time |
| `destination_url` | Required immutable snapshot copied from the logical delivery at claim. V2 diagnostics expose only its safe origin |
| `send_authorized_at` | New nullable internal timestamp. Set once by the current owner, under the delivery lock, before outbound transport. A definitely committed marker grants one send. No marker plus atomic revocation proves a stale attempt cannot begin sending |
| `transport_closed_at` | New nullable internal timestamp. Positive receipt from the original execution only after the transport is fully closed and cannot reopen. Persist with a known outcome ordinarily. For an unexpected interrupted path with no finalized outcome, a separately committed receipt can establish that another attempt would not overlap |
| `request_started_at` | New nullable public timestamp for when POST transmission begins, captured by the HTTP request boundary. Persist it when known. Authorization, DNS and connection setup alone are insufficient |
| `completed_at`, `outcome`, `http_status`, `duration_ms`, `error_category` | Write atomically with delivery state. Open attempts have no completed outcome. Final valid HTTP status is real, duration is monotonic if measured, and interrupted records can have unknown status, duration or request time. Completion is at or after claim |
| `response_excerpt` | Retain the existing nullable column during migration. Omit the field from v2 entirely, including on historical attempts. Stop writing receiver text at the v1 privacy cutover. Use static categories and safe details for operator guidance. Never expose response headers |

## State and ownership

| Trigger | Durable decision |
| --- | --- |
| First eligible job | Lock delivery row, claim Pending as Processing, write attempt 1. A duplicate job observes the new state |
| Current worker enters transport | Commit the one-use authorization marker before any outbound transport I/O. Reject terminal/stale ownership and ambiguous authorization. Use a local monotonic deadline and recheck at the final POST write boundary. A worker paused after that check may complete its original authorized write. No open row transaction spans HTTP |
| Known final response or classified transport failure | Under the delivery lock, close the current attempt, record proof of closure if applicable, persist the outcome, and move to Delivered (valid 2xx) or Failed. No recovery of a known ordinary failure |
| Initial attempt is stale | At 30 seconds from claim, recover only when the predecessor can be atomically fenced before authorization or has durable transport-closure proof without a known final outcome. Claim attempt 2 in the same transaction that closes the old attempt as interrupted |
| No proof or no recoverable claim before deadline | At 90 seconds from initial claim, the independent database-only deadline loop terminalizes Processing as Failed/unknown outcome and closes its unfinished attempt. No replacement job may authorize or send |
| Recovery attempt is stale | At 30 seconds from recovery claim, terminalize as Failed/unknown outcome without further sends |
| Late release or completion | Conditional update fails if ownership, state, or open attempt no longer matches. Emit safe operational context, preserve authoritative history |

Use delivery-row-first locking for claim, authorization, completion and recovery. An unresolved old POST may already have reached a receiver even when the resulting record is Failed/unknown. The worker cannot authorize a second send on the evidence of a lease, lost session or job timeout alone.

## Migration and rollout

1. Audit for cross-application associations, invalid statuses and non-object payloads before validation. Record any required data repair explicitly; never auto-repoint a tenant relationship.
2. Add timing columns and unique parent indexes on `(application_id, id)` using reversible migrations. For populated environments build indexes concurrently, add checks and composite foreign keys without a blocking full-table validation, and validate them separately. Keep existing indexes, UUIDs and relationships until compatibility is verified. [PostgreSQL foreign-key rules](https://www.postgresql.org/docs/17/ddl-constraints.html) · [PostgreSQL constraint validation](https://www.postgresql.org/docs/17/sql-altertable.html)
3. Quiet and stop legacy Sidekiq workers before enabling the new ownership protocol. Mark any unfinished legacy Processing attempt as already authorized without proven closure, using its known start time as the migration sentinel. Do not fabricate `request_started_at`, response codes or completion. Pending work and completed history remain valid.
4. Start updated workers after the cutover and allow the sweep to recover pending rows and close expired unknown outcomes. Keep the primary-database deadline loop independent of Redis dispatch and release its database checkout at the end of each bounded pass. A version rollback requires stopping new workers and assessing open marked attempts before old behavior can resume.
