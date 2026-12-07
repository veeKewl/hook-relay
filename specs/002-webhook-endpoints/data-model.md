# Data Model: Webhook Endpoints & Event Subscriptions

Phase 1 output for `/speckit-plan`. Derived from the feature spec's Key
Entities section and Functional Requirements; resolves field types and
constraints using the decisions in `research.md`.

## EventType (not a table)

A plain Ruby module, `EventType`, holding the global catalog as a frozen
constant and one helper:

```ruby
module EventType
  CATALOG = %w[
    order.created order.updated order.cancelled
    payment.succeeded payment.failed
    invoice.paid customer.created subscription.updated
  ].freeze

  def self.valid?(name)
    CATALOG.include?(name)
  end

  def self.supported_by?(application, name)
    application.supported_event_types.nil? \
      ? valid?(name) \
      : application.supported_event_types.include?(name)
  end
end
```

Not created, renamed, or deleted by any user action in this feature
(research.md §4). `GET /api/v1/event_types` exposes `CATALOG` read-only
(`contracts/event-types-api.md`).

## Application *(existing entity, extended)*

One additive column; every Phase 3 field, validation, and behavior is
unchanged.

| Field | Type | Constraints | Notes |
|---|---|---|---|
| `supported_event_types` | text[] | nullable | `NULL` = supports the full `EventType::CATALOG` (default for a newly created application — User Story 5 scenario 1). A non-null array is the owner-configured subset; every element MUST be a member of `EventType::CATALOG` (validated on assignment, 422 `validation_failed` otherwise). |

New association: `has_many :webhook_endpoints, dependent: :restrict_with_exception`
(mirrors `Workspace#applications` — an application with endpoints cannot be
hard-deleted, consistent with there being no hard-delete capability for
either entity in this feature).

## WebhookEndpoint

Represents a destination HookRelay will send a specific application's
events to, once outbound delivery exists (FR-001–FR-011, FR-017–FR-024).

| Field | Type | Constraints | Notes |
|---|---|---|---|
| `id` | uuid | PK, default `gen_random_uuid()` | |
| `application_id` | uuid | FK → `applications.id`, not null, indexed | Every query MUST filter transitively to the requester's workspace through this FK (Principle V) |
| `name` | string | not null, length 1..100 | Not unique (spec Edge Cases) |
| `destination_url` | string | not null | `https://` only; rejects literal private/loopback/link-local IPs and a small hostname denylist at write time (research.md §2); re-validated in full at actual delivery time in a later phase (FR-004) |
| `description` | text | nullable, length ≤ 1000 | |
| `status` | string (enum) | not null, one of `active` / `disabled` / `archived`, default `active` | Any value may be set to any other directly through `update` — no state-machine guard (research.md §5) |
| `signing_secret_digest` | string | not null | `BCrypt::Password.create(secret)`; never serialized |
| `signing_secret_prefix` | string | not null | e.g. `"whsec_a1b2c3d4"`; safe to display (research.md §3) |
| `secret_rotated_at` | datetime | not null | Set at creation and on every rotation |
| `created_at` / `updated_at` | datetime | not null | `updated_at` advances on every field edit, status change, and secret rotation |

### Validation rules (FR-002, FR-003, FR-006, FR-008)

- `name`: present after trimming; 1–100 characters.
- `destination_url`: present; well-formed; `https://` scheme only; fails the
  checks in research.md §2 → rejected with a field-level error (code detail
  naming the specific reason: `scheme`, `private_address`, or
  `denylisted_host`).
- `status`: one of the three enum values; not required on create (defaults
  to `active` unless the creator explicitly sets it `disabled`, per FR-001).
- A signing secret is generated and hashed in a `before_create` callback —
  never user-settable directly.

### Associations

- `belongs_to :application`
- `has_many :event_subscriptions, dependent: :destroy`

### State transitions

```text
                 ┌────────┐
        ┌───────▶│ active │◀───────┐
        │        └────────┘        │
        │          ▲   │           │
        │          │   │           │
   ┌──────────┐    │   │    ┌──────────┐
   │ disabled │◀───┘   └───▶│ archived │
   └──────────┘             └──────────┘
        ▲                         │
        └─────────────────────────┘
```

- Every one of the six directed edges above is allowed at any time via a
  single `PATCH .../endpoints/:id` with `{"status": "..."}` — no edge is
  disallowed or requires an intermediate state (Clarifications; research.md
  §5).
- "Eligible for future event delivery" (a derived property, not a stored
  column — spec Assumptions) = `status == "active"` AND the owning
  `Application`'s own `status == "active"` (FR-024). Changing an endpoint's
  own status never affects any other endpoint or its owning application.
- Editing any field (name, destination_url, description) and rotating the
  signing secret are both permitted regardless of current status
  (Clarifications) — unlike `Application`, there is no "must restore before
  editing" guard.
- No hard-delete; `archived` is the terminal "no longer needed" state and
  retains full history (spec Assumptions).

### Indexes

- `webhook_endpoints_application_id_idx` on `application_id` (ownership
  queries, and joined workspace-wide listing via
  `applications.workspace_id`).
- `webhook_endpoints_application_id_status_idx` on `(application_id,
  status)` (an application's own detail view default-filters to
  non-archived endpoints).
- Cursor pagination (mirrors `research.md` from Phase 3, extended by this
  feature's §7) orders by `(created_at, id)`; no additional index required
  beyond the above at this feature's scale.

## EventSubscription

Represents one event type a specific endpoint receives (FR-012–FR-016).

| Field | Type | Constraints | Notes |
|---|---|---|---|
| `id` | uuid | PK, default `gen_random_uuid()` | Addressed directly for deletion (research.md §6) |
| `webhook_endpoint_id` | uuid | FK → `webhook_endpoints.id`, not null, indexed | |
| `event_type` | string | not null | Must be a member of `EventType::CATALOG`, and currently in the owning application's supported set (`EventType.supported_by?`) at creation time |
| `created_at` | datetime | not null | No `updated_at` — a subscription is created or deleted, never edited in place |

### Validation rules (FR-014, FR-015)

- `event_type`: present; must satisfy `EventType.supported_by?(endpoint.application, event_type)` at creation time — rejected with a field-level `validation_failed` error naming the unsupported type otherwise (FR-014). This check runs only at creation; an existing subscription is never retroactively invalidated if the application's supported set later shrinks (FR-016).
- Uniqueness: `(webhook_endpoint_id, event_type)` must be unique — a duplicate create attempt returns `200` with an informational `error.code: "already_subscribed"` alongside the existing (unchanged) subscription data, the same non-destructive-no-op idiom Phase 3 uses for `already_archived`/`already_active` (FR-015).

### Associations

- `belongs_to :webhook_endpoint`

### Indexes

- `event_subscriptions_webhook_endpoint_id_event_type_idx`, a unique index
  on `(webhook_endpoint_id, event_type)` — enforces FR-015's duplicate
  rejection at the database level regardless of application-layer races
  (same last-line-of-defense pattern as Phase 3's name-uniqueness index).
- `event_subscriptions_webhook_endpoint_id_idx` on `webhook_endpoint_id`
  (loading an endpoint's current subscriptions).
