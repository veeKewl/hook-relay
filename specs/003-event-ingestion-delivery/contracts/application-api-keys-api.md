# API Contract: Application API Keys

`/api/v1/applications/:application_id/api_keys` — workspace authentication
(`X-Workspace-Token`) for every action (User Story 9; FR-049–FR-053). The
plaintext key itself (used against `events-api.md`'s `POST /api/v1/events`)
is a completely separate credential type from the workspace token used
here to manage it.

## Common shapes

**ApplicationApiKey object** (standard read — no secret material):

```json
{
  "id": "4d5e6f7a-....",
  "application_id": "6b1f2e2e-....",
  "label": "Production server",
  "display_prefix": "hr_live_a1b2c3d4",
  "revoked_at": null,
  "created_at": "2026-12-07T12:00:00Z"
}
```

**ApplicationApiKey object, creation response only** (carries the one-time
plaintext key):

```json
{
  "id": "4d5e6f7a-....",
  "application_id": "6b1f2e2e-....",
  "label": "Production server",
  "api_key": "hr_live_a1b2c3d4e5f6g7h8j9k0m1n2p3q4r5s6t7u8v9w0x1y2",
  "display_prefix": "hr_live_a1b2c3d4",
  "revoked_at": null,
  "created_at": "2026-12-07T12:00:00Z"
}
```

`api_key` appears **only** in the `POST` response below, never on
index/show (FR-050).

## `POST /api/v1/applications/:application_id/api_keys` — create a key

(FR-049–FR-051; User Story 9 Scenarios 1, 3.)

**Request**: `{ "label": "Production server" }`

**201 Created**: `{ "data": { "...": "ApplicationApiKey object, creation response shape" } }`

**404** — `application_id` does not exist or belongs to a different
workspace (FR-053).

**422** — `label` missing/blank/too long: `{ "error": { "code": "validation_failed", "message": "...", "details": { "label": ["can't be blank"] } } }`.

## `GET /api/v1/applications/:application_id/api_keys` — list keys

(FR-052; User Story 9 Scenario 2.)

**200 response**: `{ "data": [ {"...": "ApplicationApiKey object, standard shape"} ] }` — every key the application has ever had, active and revoked alike (so an owner can see rotation history), ordered newest-first. Not paginated (an application's key count is expected to stay small; add cursor pagination only if that assumption changes).

## `DELETE /api/v1/applications/:application_id/api_keys/:id` — revoke a key

(FR-052; User Story 9 Scenario 4.)

**200 response** (both newly-revoked and already-revoked — idempotent, not
an error): `{ "data": { "...": "ApplicationApiKey object, standard shape, revoked_at now set" } }`

**404** — `application_id` or `:id` does not exist, or the key does not
belong to that application/workspace (FR-053).

A revoked key immediately stops authenticating `POST /api/v1/events`
(`contracts/events-api.md`'s `401 unauthenticated` response, indistinguishable
from an unknown key, per FR-003); any event it already caused to be
published is entirely unaffected (data-model.md's "no referential link"
note).
