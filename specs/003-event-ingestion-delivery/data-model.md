# Data Model: Event Ingestion & Asynchronous Webhook Delivery

Phase 1 output for `/speckit-plan`. Derived from the feature spec's Key
Entities section and Functional Requirements; resolves field types,
constraints, and concurrency behavior using the decisions in `research.md`.

## Application *(existing entity, extended)*

New associations only: `has_many :events, dependent: :restrict_with_exception`,
`has_many :application_api_keys, dependent: :destroy`. No field, validation,
or existing behavior changes.

## WebhookEndpoint *(existing entity, extended)*

One additive, encrypted column; every Phase 4 field, validation, and
behavior is unchanged.

| Field | Type | Constraints | Notes |
|---|---|---|---|
| `signing_secret_ciphertext` | text | nullable | `encrypts :signing_secret_ciphertext` (Rails Active Record Encryption, non-deterministic). `NULL` for every endpoint created before this feature shipped — such an endpoint is **ineligible for delivery** until rotated (FR-031, research.md §4). Populated by both initial creation and `#rotate_secret!`. Never serialized; never logged (research.md §9). |

`#usable_signing_secret` reads and decrypts this column (`nil` if absent).
`Deliveries::Signer` (below) is the only caller.

**API serialization**: the standard read response (`contracts/endpoints-api-extension.md`)
gains one additive, non-sensitive boolean field, `needs_secret_rotation`
(`true` when `signing_secret_ciphertext` is `nil`), so the Endpoints UI can
visibly flag such an endpoint (spec FR-031's "visibly flags that state")
without exposing anything about the field itself.

## Event

A single occurrence an application published to HookRelay (FR-001,
FR-011).

| Field | Type | Constraints | Notes |
|---|---|---|---|
| `id` | uuid | PK, default `gen_random_uuid()` | |
| `application_id` | uuid | FK → `applications.id`, not null, indexed | Direct FK (not only reachable via a join) so every list/scope query is a first-class tenant scope (Principle V, plan.md Constitution Check) |
| `event_type` | string | not null | Validated against `EventType::CATALOG` and the application's current `supported_event_types` at publish time (FR-005) — not re-validated later |
| `payload` | jsonb | not null | Must be a JSON object (FR-006); the *request* carrying it is size-limited before parsing (research.md §11) — not a column constraint |
| `idempotency_key` | string | nullable | See unique index below |
| `created_at` | datetime | not null | No `updated_at` — an `Event` is immutable once created |

**Indexes / constraints**:
- `index_events_on_application_id`
- `index_events_on_application_id_and_idempotency_key, unique: true, where: "idempotency_key IS NOT NULL"` — backs FR-008/FR-009/FR-010 and the conflict-detection flow in research.md §5.
- `index_events_on_application_id_and_created_at` — backs the workspace-scoped Events list (FR-039), ordered newest-first with cursor pagination (mirrors `CursorPaginatable`, already used by Applications/Endpoints).

**Validation rules**:
- `event_type`: present; `EventType.supported_by?(application, event_type)` must be true (FR-005).
- `payload`: present; must deserialize to a JSON object, not an array/scalar (FR-006).
- `idempotency_key`: when present, length-bounded (e.g. ≤255 chars) but otherwise opaque client-supplied text.

**Immutability**: an `Event` is never updated after creation; a repeated
publish with a matching idempotency key returns the existing row untouched
(FR-009).

## Delivery

One logical "this event should go to this endpoint" record (FR-012–FR-015,
FR-032–FR-037).

| Field | Type | Constraints | Notes |
|---|---|---|---|
| `id` | uuid | PK, default `gen_random_uuid()` | |
| `event_id` | uuid | FK → `events.id`, not null, indexed | |
| `webhook_endpoint_id` | uuid | FK → `webhook_endpoints.id`, not null, indexed | |
| `application_id` | uuid | FK → `applications.id`, not null, indexed | Denormalized from `event.application_id` at creation, purely so delivery-list queries and authorization scoping never need to join through `events` (Principle V) |
| `status` | string (enum) | not null, one of `pending` / `processing` / `delivered` / `failed`, default `pending` | `delivered`/`failed` are terminal (FR-033); only ever changed by the atomic claim/complete updates in research.md §2, never by a plain `update` |
| `destination_url` | string | not null | Snapshotted from the endpoint at creation time (FR-015); never changes after creation, even if the endpoint's own URL is later edited |
| `attempts_count` | integer | not null, default 0 | Incremented by the same atomic claim query that transitions `pending`/stale-`processing` → `processing` (research.md §2); capped at 2 (research.md §8, FR-021) |
| `current_attempt_id` | uuid | nullable, **no FK constraint** | The fencing token (research.md §2) — identifies which attempt, in-flight or just-completed, is allowed to write this delivery's outcome. No foreign key: `claim` must set this to a new id in the same statement that transitions `status`, *before* that `DeliveryAttempt` row exists (research.md §2 explains why); the real integrity guarantee is the unique index below, not a FK here. |
| `last_attempt_started_at` | datetime | nullable | Set on every claim; read by the sweeper to detect staleness (research.md §3, §8) |
| `last_enqueued_at` | datetime | nullable | Set by the sweeper's own small CAS before each `DeliveryJob.perform_async` it triggers, so a backlog of sweeper ticks cannot pile up redundant enqueues for the same delivery (research.md §3) — a queue-growth optimization only, not a correctness mechanism |
| `created_at` / `updated_at` | datetime | not null | |

**Indexes / constraints**:
- `index_deliveries_on_event_id_and_webhook_endpoint_id, unique: true` — the "at most one delivery record per (event, endpoint) pair" guarantee (FR-013), enforced at the DB level so even a theoretical double-execution of the synchronous fan-out (research.md §1) cannot create a duplicate; the fan-out code additionally uses `insert_all(..., unique_by: ...)` so a conflict is silently ignored rather than raising.
- `index_deliveries_on_application_id_and_created_at` — backs the workspace-scoped Deliveries list (FR-039).
- `index_deliveries_on_status_and_last_attempt_started_at` — backs the sweeper's poll query (research.md §3).

**State transitions**: every transition below is performed by exactly one
of the two atomic operations defined once, authoritatively, in
research.md §2 (`claim` or `force_fail_if_exhausted`) — never a plain
ActiveRecord `save`, and never performed by the sweeper directly (the
sweeper only decides *when* to trigger one, research.md §3):

```text
pending ──(claim, via DeliveryJob)────────────────────────────► processing
processing ──(2xx response)───────────────────────────────────► delivered   [terminal]
processing ──(4xx/5xx, network failure, timeout)──────────────► failed      [terminal]
processing, stale, attempts_count < 2 ──(claim, via DeliveryJob)► processing (re-claimed, attempts_count += 1, dangling prior attempt closed as "interrupted")
processing, stale, attempts_count == 2 ──(force_fail_if_exhausted)► failed ("interrupted") [terminal]
```

No transition out of `delivered` or `failed` exists (FR-033).

## DeliveryAttempt

One concrete try at sending a `Delivery` (FR-024, FR-033–FR-035).

| Field | Type | Constraints | Notes |
|---|---|---|---|
| `id` | uuid | PK, default `gen_random_uuid()` | Internal identifier only — **not** what is sent as `X-HookRelay-Delivery-Id` (that header carries the parent `Delivery`'s own `id`, so a receiver's dedup key stays the same across a recovery attempt — see `contracts/webhook-delivery-contract.md`); this attempt's own `attempt_number` is sent separately as `X-HookRelay-Attempt`, for diagnostic purposes only |
| `delivery_id` | uuid | FK → `deliveries.id`, not null, indexed | |
| `attempt_number` | integer | not null | 1 for the original attempt, 2 for a sweeper-triggered recovery attempt; never higher (research.md §8) |
| `destination_url` | string | not null | Copied from the parent `Delivery` at claim time (always identical to it in this feature, but stored per-attempt so an attempt's history is fully self-contained per FR-024) |
| `outcome` | string (enum) | nullable until completion, then one of `delivered` / `failed` | Written atomically with every other outcome field (FR-035) |
| `http_status` | integer | nullable | Present only when a response was actually received |
| `duration_ms` | integer | nullable | Present only once `completed_at` is set |
| `error_category` | string (enum) | nullable | One of: `http_error`, `redirect_not_followed`, `timeout`, `connection_failed`, `dns_failure`, `tls_error`, `unsafe_destination`, `secret_needs_rotation`, `interrupted`. An attempt whose `error_category` is `unsafe_destination` or `secret_needs_rotation` is still recorded as a completed, failed attempt row (not skipped silently) — the diagnostic reason is exactly what FR-030/FR-045 require surfacing. |
| `response_excerpt` | text | nullable, truncated to 4KB | Never the endpoint's secret, an API key, or a workspace token (FR-036) — those cannot appear here by construction, since this field only ever holds bytes read from the destination's own HTTP response |
| `started_at` | datetime | not null | Set at claim time |
| `completed_at` | datetime | nullable | Set atomically with `outcome` et al.; `NULL` means still in flight (or, after sweeper recovery/interruption, the attempt was force-completed with `interrupted`) |

**Indexes**: `index_delivery_attempts_on_delivery_id_and_attempt_number, unique: true` — the DB-level guarantee that two attempts for the same delivery can never share a number (this, not a FK on `deliveries.current_attempt_id`, is what actually enforces attempt integrity — research.md §2).

**Note on "normally exactly one, may have a second"**: a `Delivery` with
`attempts_count: 1` has exactly one `DeliveryAttempt` row; one with
`attempts_count: 2` has two, and its first attempt's row is guaranteed to
have a non-null `completed_at` (either a real outcome, if it finished late,
or `"interrupted"`, if the sweeper force-closed it) by the time the second
exists — the sweeper's recovery step always closes the dangling attempt in
the same transaction that creates the new one.

## ApplicationApiKey

A credential, scoped to exactly one Application, authenticating
event-publishing requests on its behalf (FR-049–FR-053, research.md §6).

| Field | Type | Constraints | Notes |
|---|---|---|---|
| `id` | uuid | PK, default `gen_random_uuid()` | |
| `application_id` | uuid | FK → `applications.id`, not null, indexed | |
| `label` | string | not null, length 1..100 | User-supplied, not unique |
| `lookup_id` | string | not null, unique, indexed | 12-char random base36; embedded in the plaintext token; not secret itself |
| `key_salt` | string | not null | Random per-row salt (`SecureRandom.hex(16)`) |
| `key_digest` | string | not null | `SHA256(key_salt + secret)`, hex — never the plaintext secret |
| `display_prefix` | string | not null | e.g. `"hr_live_a1b2c3d4"` — safe to display alongside `label` in a list (FR-052) |
| `revoked_at` | datetime | nullable | `NULL` = active. Revoking sets this once; revoking again is a no-op returning the same state (FR-052) |
| `created_at` | datetime | not null | |

**Validation rules**: `label` present, 1–100 chars. `lookup_id` generated
server-side, collision-retried (vanishingly unlikely at 12 base36 chars,
but retried rather than assumed unique).

**Lifecycle**: created via `POST` (FR-049), the plaintext token shown
exactly once in that response body and never again (FR-050); an
application may hold several simultaneously active rows (FR-051); revoked
rows are excluded from authentication (FR-052) but never deleted (so
revocation history and any already-published events' provenance remain
intact — no referential link from `Event` to the key that authenticated
it is kept, by design, since the key's own lifecycle is independent of
events it already caused to be published).

## Concurrency summary (how the pieces above fit together)

1. **Publish** (`Events::Publisher`, one DB transaction): validate →
   insert `Event` (idempotency conflict handling per research.md §5) →
   synchronously match subscriptions (FR-012) → `Delivery.insert_all(...,
   unique_by: [:event_id, :webhook_endpoint_id])` for every eligible
   endpoint → commit.
2. **Enqueue** (after the transaction commits, still in the request):
   `DeliveryJob.perform_async(delivery.id)` for each created `Delivery` id.
   A failure here (Redis unreachable) is caught and logged, not raised to
   the client — the row is `pending` and the sweeper will find it
   (research.md §3).
3. **Claim** (`DeliveryJob#perform` → `Deliveries::Dispatcher#call`): the
   `claim` transaction (research.md §2) — creates the `DeliveryAttempt` row
   and closes any dangling prior one, all inside the same transaction that
   claims the delivery; `claim` returning `nil` → no-op, job ends.
4. **Attempt**: `Deliveries::SafeRequestClient` (research.md §7) performs
   the SSRF-safe, signed (`Deliveries::Signer`) HTTP call, bounded by the
   monotonic deadline (research.md §8).
5. **Complete**: the attempt-scoped, fencing-token-guarded outcome update
   (research.md §2) — only possible if this attempt's id still matches
   `current_attempt_id`.
6. **Recover** (`Deliveries::Sweeper`, independent of the above, on its own
   timer, research.md §3): finds stale `pending`/`processing` rows and
   either enqueues another `DeliveryJob` run (→ step 3, which performs the
   actual re-claim as attempt 2) or, if already at the attempt cap, calls
   `force_fail_if_exhausted` directly (research.md §2, §8) — the sweeper
   itself never claims or completes a delivery.
