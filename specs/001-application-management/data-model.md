# Data Model: Application Management

Phase 1 output for `/speckit-plan`. Derived from the feature spec's Key
Entities section and Functional Requirements; resolves field types and
constraints using the decisions in `research.md`.

## Workspace

The tenant boundary every application belongs to. Minimal in this feature —
full provisioning, membership, and real authentication belong to the
prerequisite auth feature (see spec Assumptions and `research.md` §2); this
feature only needs enough of a `Workspace` row to scope applications to and
to resolve the interim `X-Workspace-Token` credential against.

| Field | Type | Constraints | Notes |
|---|---|---|---|
| `id` | uuid | PK, default `gen_random_uuid()` | |
| `name` | string | not null | Display name; not user-editable via this feature |
| `api_token` | string | not null, unique, indexed | Opaque credential for the interim auth seam (research.md §2); replaced by the prerequisite auth feature's real mechanism without changing this table's consumers |
| `created_at` / `updated_at` | datetime | not null | |

No state transitions; out of scope for this feature beyond existing as the
FK target.

## Application

Represents an external system that will publish events through HookRelay
(FR-001–FR-019).

| Field | Type | Constraints | Notes |
|---|---|---|---|
| `id` | uuid | PK, default `gen_random_uuid()` | Exposed to clients; never a sequential value (research.md §1) |
| `workspace_id` | uuid | FK → `workspaces.id`, not null, indexed | Every query MUST filter on this (Principle V) |
| `name` | string | not null, length 2..100 | Uniqueness enforced per workspace, case-insensitive, whitespace-trimmed (FR-002) |
| `description` | text | nullable | Free text, length ≤ 1000 |
| `environment` | string (enum) | not null, one of `development` / `staging` / `production`, default `development` | Fixed set per spec Assumptions |
| `status` | string (enum) | not null, one of `active` / `archived`, default `active` | Only transition is `active ↔ archived` (FR-011, FR-012) |
| `archived_at` | datetime | nullable | Set on archive, cleared on restore; supports historical reporting beyond the boolean status |
| `created_at` / `updated_at` | datetime | not null | `updated_at` advances on every edit and on archive/restore (FR-009, user story 4 scenario 1) |

### Validation rules (FR-002, FR-003, FR-009, FR-012)

- `name`: present after trimming; 2–100 characters; unique within
  `workspace_id` comparing `lower(trim(name))` — enforced both at the
  application layer (clear 422 error) and by a database unique index (last
  line of defense against race conditions).
- `description`: optional; ≤ 1000 characters when present.
- `environment`: must be one of the fixed enum values; reject anything else
  with a field-level error.
- `status`: not directly settable through create/update; only changed via
  the archive/restore actions.

### State transitions

```text
          create
            │
            ▼
        ┌────────┐   archive   ┌──────────┐
        │ active │ ──────────▶ │ archived │
        └────────┘ ◀────────── └──────────┘
                      restore
```

- `active → archived`: allowed any time via the archive action; sets
  `archived_at = now`. Archiving an already-archived application is a no-op
  that returns the current state, not an error (FR-011, User Story 5
  scenario 4).
- `archived → active`: allowed via the restore action, **re-running the same
  name-uniqueness validation as creation**; rejected with a 422
  naming-conflict error (not auto-renamed) if another active application in
  the workspace now holds that name (FR-012, User Story 5 scenario 3). Sets
  `archived_at = nil`.
- No other transitions exist; there is no hard-delete in this feature
  (spec Assumptions).
- Editing (`PATCH`) is only permitted while `status = active` (FR-010);
  attempting it while `archived` returns a 422/409-class error explaining
  that the application must be restored first.

### Indexes

- `applications_workspace_id_idx` on `workspace_id` (list/search queries).
- `applications_workspace_id_lower_name_idx`, a unique index on
  `(workspace_id, lower(name))` — enforces FR-002's per-workspace uniqueness
  at the database level regardless of application-layer races.
- `applications_workspace_id_status_idx` on `(workspace_id, status)`
  (default "Active" list view filters this on every request).
- Cursor pagination (research.md §3) orders by `(created_at, id)`, both
  already covered by the primary key and creation order; no additional
  index required beyond the ones above at this feature's scale.
