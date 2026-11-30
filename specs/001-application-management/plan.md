# Implementation Plan: Application Management

**Branch**: `001-application-management` | **Date**: 2026-11-30 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/001-application-management/spec.md`

**Note**: This template is filled in by the `/speckit-plan` command; its definition describes the execution workflow.

## Summary

Add a real, persisted `Application` resource (register, list/search/filter
with infinite scroll, view details, edit, archive/restore) to the Rails API,
scoped to a `Workspace` tenant boundary, and repoint the existing frontend
Applications page from the local mock engine to that real API — while every
other page keeps using the mock engine exactly as it does today. Full user
authentication is a separate, prerequisite feature (spec Assumptions); this
feature introduces only the minimal, replaceable workspace-token seam
needed to make the constitution's non-negotiable isolation and
authentication rules real and testable now (see `research.md` §2).

## Technical Context

**Language/Version**: Ruby 3.4.13 (backend, Rails 8.1.4.1) / TypeScript 5.7
+ React 19 (frontend, Vite 6)

**Primary Dependencies**: Backend — Rails (ActiveRecord, Action Controller
API), already-installed `rack-cors`/`rack-attack`; no new gems required.
Frontend — already-installed `@tanstack/react-query` (switched to
`useInfiniteQuery` for this feature's list), `react-hook-form` +
`@hookform/resolvers` + `zod`, `@tanstack/react-table`, existing shadcn/ui
components (`Sheet`, `Dialog`, `Select`, `Badge`); no new frontend
dependency.

**Storage**: PostgreSQL (`workspaces`, `applications` tables — see
`data-model.md`). No Redis/Sidekiq involvement; every operation in this
feature is synchronous (constitution Principle VII's background-job
guidance applies to delivery processing, not this CRUD resource).

**Testing**: Backend — RSpec request specs + model specs, FactoryBot
factories, WebMock's no-real-network default (unaffected, no outbound HTTP
in this feature). Frontend — Vitest + React Testing Library for
components/hooks, Playwright for the end-to-end create→search→view→edit→
archive→restore journey.

**Target Platform**: Linux server (Rails API, already Dockerized) and the
browser (existing React SPA) — no new platform.

**Project Type**: Web application (existing `backend/` + `frontend/`
structure; "Option 2" below).

**Performance Goals**: List responds and the UI is interactive within the
existing app's normal latency budget; infinite-scroll pagination keeps each
page request small and bounded (default 25, max 100 rows) regardless of
total workspace size (SC-001, SC-002).

**Constraints**: Every application-management request MUST be authenticated
and workspace-scoped before touching data (Principle V/VI, FR-015); no such
endpoint may be reachable unauthenticated in a public deployment. The
existing mock engine and its consumers (Endpoints, Events, Deliveries,
Failed Deliveries, API Keys, Overview, the "Publish test event" flow) MUST
continue to function unchanged (FR-017) — this feature does not touch
`frontend/src/lib/mock-engine`.

**Scale/Scope**: One new backend resource (`Application`, plus the minimal
`Workspace` it belongs to), 6 REST endpoints, one frontend feature folder
migrated from mock to real data. Explicitly excludes endpoints, events,
deliveries, API key issuance, billing, and background processing (spec
scope boundary).

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-checked after Phase 1 design below.*

| Principle | Status | Notes |
|---|---|---|
| I. Modular Monolith Architecture | PASS | New resource lives inside the existing Rails monolith and React SPA; REST only; Postgres only; no new service or datastore. |
| II. Layered Separation of Concerns | PASS | Thin `Api::V1::ApplicationsController`; validation/state-machine logic on the `Application` model (no service object needed yet — a single model's own validations and two instance methods, `archive!`/`restore!`, are enough; introducing a service object now would be the premature abstraction Principle X warns against). |
| III. Strong Typing & Reusable Frontend Components | PASS | TS strict throughout; Zod schemas validate the real API's responses and this feature's forms exactly as the mock engine's schemas do today; reuses the existing `DataTable`, `Sheet`, `Dialog`, `ApplicationSwitcher` components rather than introducing new ones. |
| IV. REST API Consistency & Explicit Versioning | PASS | All endpoints under `/api/v1/applications`; see `contracts/applications-api.md` for the full, versioned contract and shared error/envelope shape. |
| V. Multi-Tenant Isolation & Authorization (NON-NEGOTIABLE) | PASS | Every query scoped to `workspace_id` at the model/controller boundary (`data-model.md`); FR-008/FR-016 covered by identical 404s; a cross-workspace-rejection request spec is mandatory per FR-018/constitution Principle IX. |
| VI. Webhook & API Security (NON-NEGOTIABLE) | PASS, with a documented interim seam | No webhook delivery or API-key issuance in this feature, so signing/SSRF rules don't apply yet. The authentication rule that *does* apply (no unauthenticated application-management endpoint) is satisfied by the interim workspace-token seam in `research.md` §2, explicitly called out below as a bounded, replaceable seam rather than a finished auth system. |
| VII. Idempotent, Durable, Reliable Delivery | N/A for this feature | No delivery/event processing in scope; the durability requirement that does apply (Postgres persistence surviving restart, FR-014) is satisfied by ordinary ActiveRecord persistence. |
| VIII. Observability & Failure Handling | PASS | Standard Rails request logging plus the contract's structured error codes (`contracts/applications-api.md`) give enough to reconstruct what happened; no bespoke audit trail is required per the clarification that all workspace members are equally authorized (no per-actor attribution requirement in this feature). |
| IX. Test-First Reliability | PASS | `quickstart.md` enumerates the required automated-test entry points; `/speckit-tasks` will sequence them so tests exist alongside each behavior, including the mandatory negative-case tests for isolation and auth. |
| X. Simplicity & Incremental, Spec-Driven Delivery | PASS | No service-object layer, no JSON:API serializer, no roles/permissions table, no audit log, no background job — each deliberately deferred per `research.md` because the spec's clarifications and assumptions don't yet need them. |

No violations requiring justification beyond the one documented, bounded
seam below (Complexity Tracking).

## Project Structure

### Documentation (this feature)

```text
specs/001-application-management/
├── plan.md              # This file (/speckit-plan command output)
├── research.md          # Phase 0 output (/speckit-plan command)
├── data-model.md         # Phase 1 output (/speckit-plan command)
├── quickstart.md         # Phase 1 output (/speckit-plan command)
├── contracts/            # Phase 1 output (/speckit-plan command)
│   └── applications-api.md
└── tasks.md              # Phase 2 output (/speckit-tasks command — NOT created by /speckit-plan)
```

### Source Code (repository root)

```text
backend/
├── app/
│   ├── controllers/api/v1/
│   │   └── applications_controller.rb      # NEW — thin: auth, params, render
│   ├── models/
│   │   ├── workspace.rb                    # NEW — minimal tenant record + interim token
│   │   └── application.rb                  # NEW — validations, archive!/restore!
│   └── controllers/concerns/
│       └── authenticates_workspace.rb      # NEW — the before_action seam (research.md §2)
├── db/migrate/
│   ├── ..._create_workspaces.rb            # NEW
│   └── ..._create_applications.rb          # NEW
├── spec/
│   ├── requests/api/v1/applications_spec.rb  # NEW
│   ├── models/application_spec.rb            # NEW
│   └── factories/
│       ├── workspaces.rb                     # NEW
│       └── applications.rb                   # NEW
└── config/routes.rb                        # MODIFIED — add applications resources under /api/v1

frontend/
├── src/
│   ├── lib/
│   │   ├── api/                            # NEW — real HTTP client, used only by this feature
│   │   │   ├── http-client.ts              # NEW — fetch wrapper, workspace-token header, error envelope
│   │   │   └── applications.ts             # NEW — real applications API functions (mirrors mock-engine/api.ts's shape for this resource)
│   │   └── mock-engine/                    # UNCHANGED — still backs every other page
│   ├── hooks/
│   │   └── use-applications.ts             # MODIFIED — now calls src/lib/api/applications.ts instead of mock-engine; useInfiniteQuery for the list
│   └── features/applications/
│       ├── applications-page.tsx           # MODIFIED — infinite-scroll list, search/filter controls
│       ├── application-detail-sheet.tsx    # NEW — view/edit/archive/restore
│       └── create-application-dialog.tsx   # MODIFIED — real validation errors surfaced from the API
└── e2e/
    └── application-management.spec.ts      # NEW
```

**Structure Decision**: Existing "web application" layout (`backend/` +
`frontend/`) is reused as-is — this is Option 2 from the template, already
the repository's structure. Nothing moves; only the files listed above are
added or modified. The real API client is deliberately isolated under
`frontend/src/lib/api/` (new) rather than inside `frontend/src/lib/mock-engine/`,
so there is no ambiguity about which pages talk to which data source.

## Complexity Tracking

> One deliberate, bounded deviation is recorded here — not a constitution
> violation, but documented per Principle X's requirement that any added
> complexity be justified rather than silently introduced.

| Addition | Why Needed | Simpler Alternative Rejected Because |
|---|---|---|
| Interim `X-Workspace-Token` auth seam + minimal `Workspace` model | The constitution's Principle V/VI are non-negotiable and must be real and tested *now*, but the spec explicitly places full authentication/workspace-provisioning out of this feature's scope as a separate prerequisite. | **No auth at all until the prerequisite feature ships**: rejected — directly violates FR-015 and Principle VI; would ship application data reachable by anyone. **Build full authentication now**: rejected — explicitly out of scope per the spec's instruction to scope this feature to "application management only," and would roughly double its size for a concern the user has already signaled will be specified separately. The interim seam is scoped to be fully replaceable (same `Current.workspace` consumer, new resolver) with zero change to this feature's controllers, models, or tests. |
