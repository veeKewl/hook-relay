# API Contract: Application Management

`/api/v1/applications` — all endpoints require the interim authentication
seam (research.md §2): header `X-Workspace-Token: <token>`. Missing or
invalid token → `401` on every endpoint below, before any application data
is touched. All requests/responses are `application/json`.

## Common shapes

**Application object**:

```json
{
  "id": "6b1f2e2e-....",
  "name": "Storefront",
  "description": "Primary e-commerce storefront",
  "environment": "production",
  "status": "active",
  "created_at": "2026-11-30T12:00:00Z",
  "updated_at": "2026-11-30T12:00:00Z"
}
```

**Error shape** (any 4xx):

```json
{
  "error": {
    "code": "validation_failed",
    "message": "Name has already been taken",
    "details": { "name": ["has already been taken"] }
  }
}
```

Error codes used below: `unauthenticated`, `not_found`, `validation_failed`,
`already_archived` (informational, still `200`, see Archive).

---

## `GET /api/v1/applications`

List applications in the caller's workspace (FR-005, FR-006, FR-006a).

**Query params**:

| Param | Type | Default | Notes |
|---|---|---|---|
| `q` | string | — | Case-insensitive partial match on `name` |
| `status` | `active` \| `archived` | `active` | Omit to mean "active" (default list view); not a combined "all" — callers wanting both call it twice or use the Archived view |
| `environment` | `development` \| `staging` \| `production` | — | Exact match |
| `cursor` | string | — | Opaque, from a previous response's `meta.next_cursor` |
| `limit` | integer | 25 | Max 100 |

**200 response**:

```json
{
  "data": [ { "...": "Application object" } ],
  "meta": { "next_cursor": "eyJjcmVhdGVkX2F0Ijo...", "limit": 25 }
}
```

`meta.next_cursor` is `null` when there are no further pages (acceptance
scenario: User Story 2 #5; User Story 2 #4 for the empty case, where `data`
is `[]` and `next_cursor` is `null`).

---

## `POST /api/v1/applications`

Register a new application (FR-001–FR-004; User Story 1).

**Request**:

```json
{ "name": "Storefront", "description": "Primary storefront", "environment": "production" }
```

`description` and `environment` are optional (`environment` defaults to
`development`, per data-model.md).

**201** → the created Application object.

**422** (`validation_failed`) when `name` is blank, out of bounds, or
already used (case/whitespace-insensitive) by another application — active
or archived — in the workspace (User Story 1 scenarios 2–3). Archived
applications still "hold" their name for this check per data-model.md's
state machine — re-read: **no** — see note below.

> **Note**: per spec edge case "an application is created, archived, and
> then a new application reuses its old name" (allowed), the create/update
> uniqueness check only considers **active** applications. An archived
> application's old name is free for a new application to claim 
> immediately.

---

## `GET /api/v1/applications/{id}`

View a single application's details (FR-007; User Story 3).

**200** → the Application object (works for both active and archived; the
object's `status` field tells the caller which).

**404** (`not_found`) when `id` does not exist **or** belongs to a different
workspace — identical response either way (FR-008, FR-016).

---

## `PATCH /api/v1/applications/{id}`

Edit an active application's `name`, `description`, and/or `environment`
(FR-009; User Story 4).

**Request**: any subset of `{ "name", "description", "environment" }`.

**200** → the updated Application object (`updated_at` advances;
`created_at`/`id` unchanged).

**404** (`not_found`): per FR-008/FR-016 (wrong/foreign id).

**422** (`validation_failed`): same rules as create, including the
uniqueness check against other *active* applications (User Story 4
scenario 2).

**422** (`validation_failed`, code detail `"archived"`): the application is
archived — must be restored first (FR-010; User Story 4 scenario 3).

---

## `POST /api/v1/applications/{id}/archive`

Archive an active application (FR-011; User Story 5).

**200** → the Application object with `status: "archived"` and
`archived_at` set.

**200**, `error.code: "already_archived"` in the response body alongside the
current (unchanged) Application object, when it is already archived — a
non-destructive, non-error outcome (User Story 5 scenario 4). This is the
one endpoint where a body carries both `data` and an informational `error`
code; clients should treat it as success.

**404**: per FR-008/FR-016.

---

## `POST /api/v1/applications/{id}/restore`

Restore an archived application to active (FR-012; User Story 5).

**200** → the Application object with `status: "active"`, `archived_at:
null`.

**404**: per FR-008/FR-016.

**422** (`validation_failed`): another *active* application in the
workspace now holds this application's name — restore is rejected outright,
never auto-renamed (User Story 5 scenario 3).

**200**, informational, when already active (symmetric with archive's
no-op case).
