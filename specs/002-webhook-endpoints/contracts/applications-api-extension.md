# API Contract Extension: Application — Supported Event Types

This feature adds exactly one field to the existing, otherwise-unchanged
`/api/v1/applications` contract (`specs/001-application-management/contracts/applications-api.md`).
Every other behavior documented there (list/search/filter, create, show,
update, archive, restore, their status codes and error shapes) is
unaffected.

## Application object — field added

```json
{
  "id": "6b1f2e2e-....",
  "name": "Storefront",
  "description": "Primary e-commerce storefront",
  "environment": "production",
  "status": "active",
  "supported_event_types": null,
  "created_at": "2026-11-30T12:00:00Z",
  "updated_at": "2026-11-30T12:00:00Z"
}
```

- `supported_event_types`: `null` or an array of strings, each a member of
  `EventType::CATALOG` (`contracts/event-types-api.md`). `null` means "every
  catalog event type is supported" — the default for every application,
  including every one created before this feature shipped (no backfill
  needed; research.md §4).

## `PATCH /api/v1/applications/{id}` — accepted field added

The existing update action now additionally accepts:

```json
{ "supported_event_types": ["order.created", "payment.succeeded"] }
```

Pass `null` explicitly to revert to "supports everything."

**422** (`validation_failed`) when any entry is not a member of
`EventType::CATALOG` — error details name the invalid entry (User Story 5
scenario 2).

This field is editable regardless of the application's own `active`/
`archived` status — unlike `name`/`description`/`environment`, which per
`specs/001-application-management/contracts/applications-api.md` require
the application to be active first. **Decision**: `supported_event_types`
is exempted from that "must be restored first" guard because narrowing or
widening which events an application supports does not interact with the
name-uniqueness concern that guard exists to protect (`specs/001-application-management/data-model.md`'s state machine), and an archived
application's existing endpoints/subscriptions remain fully visible and
manageable per this feature's own Clarifications — leaving its supported
set frozen while everything attached to it stays editable would be an
inconsistent, unexplainable exception.
