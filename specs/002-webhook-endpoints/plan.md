# Implementation Plan: Webhook Endpoints & Event Subscriptions

**Branch**: `002-webhook-endpoints` | **Date**: 2026-11-30 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/002-webhook-endpoints/spec.md`

**Note**: This template is filled in by the `/speckit-plan` command; its definition describes the execution workflow.

## Summary

Add two new persisted resources to the Rails API — `WebhookEndpoint` (belongs
to an `Application`) and `EventSubscription` (belongs to a `WebhookEndpoint`)
— plus an additive `supported_event_types` association on the existing
`Application` resource, and repoint the existing frontend Endpoints page
from the mock engine to the real API, mirroring exactly how Phase 3 repointed
Applications. Event types themselves are a small, system-defined catalog
(reused from the existing frontend mock's 8 event-type strings, exposed by a
new read-only endpoint) rather than a new table. Signing secrets are
generated, bcrypt-hashed at rest, and revealed in plaintext exactly once
(creation and each rotation). No outbound HTTP request of any kind is made by
this feature; destination-URL validation is registration-time-only pattern/
range checking, explicitly documented as incomplete until Phase 5's shared
safe-request layer re-validates at actual delivery time (spec FR-004).

## Technical Context

**Language/Version**: Ruby 3.4.13 (backend, Rails 8.1.4.1) / TypeScript 5.7
+ React 19 (frontend, Vite 6) — unchanged from Phase 3.

**Primary Dependencies**: Backend — Rails (ActiveRecord, Action Controller
API), `bcrypt` (~> 3.1.7, already in `Gemfile`, previously unused —
this is its first consumer) for signing-secret hashing; no new gems.
Frontend — already-installed `@tanstack/react-query` (`useInfiniteQuery` for
the endpoint list, mirroring Applications), `react-hook-form` +
`@hookform/resolvers` + `zod`, existing shadcn/ui components (`Sheet`,
`Dialog`, `Select`, `Checkbox`, `Badge`, `AlertDialog` for confirmations); no
new frontend dependency.

**Storage**: PostgreSQL — two new tables (`webhook_endpoints`,
`event_subscriptions`) and one new nullable column on the existing
`applications` table (`supported_event_types`) — see `data-model.md`. The
global event-type catalog itself is a Ruby constant, not a table (research.md
§4). No Redis/Sidekiq involvement; every operation in this feature is
synchronous (no delivery processing exists yet).

**Testing**: Backend — RSpec request specs + model specs, FactoryBot
factories, WebMock's no-real-network default (this feature never issues an
outbound HTTP request, so this default is simply unaffected, not
specifically exercised). Frontend — Vitest + React Testing Library for
components/hooks, Playwright for the end-to-end register → subscribe →
view/search → edit → disable/archive → rotate-secret journey and the
application-level supported-event-types edit flow.

**Target Platform**: Linux server (Rails API) and the browser (React SPA) —
no new platform.

**Project Type**: Web application (existing `backend/` + `frontend/`
structure; "Option 2", same as Phase 3).

**Performance Goals**: Endpoint list responds and the UI is interactive
within the existing app's normal latency budget; infinite-scroll pagination
keeps each page request small and bounded (default 25, max 100 rows)
regardless of total workspace size, identical to Applications (SC-001,
SC-002).

**Constraints**: Every endpoint/subscription/secret-rotation request MUST be
authenticated and workspace-scoped before touching data (FR-025), reusing
the existing `AuthenticatesWorkspace` concern unchanged. No signing secret
value (plaintext or hashed) may appear in a log or error response (FR-011).
No outbound HTTP request to a destination URL is made anywhere in this
feature (spec's explicit out-of-scope boundary). The existing mock engine and
every other page that still depends on it (Events, Deliveries, Failed
Deliveries, API Keys, Overview, "Publish test event") MUST continue to
function unchanged (FR-027) — this feature only migrates
`frontend/src/features/endpoints` off the mock engine, nothing else.

**Scale/Scope**: Two new backend resources (`WebhookEndpoint`,
`EventSubscription`), one additive field on `Application`, one new read-only
endpoint (event-type catalog), ~9 new REST routes total, one frontend
feature folder (`features/endpoints`) migrated from mock to real data plus
a small addition to the existing `features/applications` detail view.
Explicitly excludes event ingestion, outbound delivery, retries, replay, and
delivery logs/analytics (spec scope boundary) — those are Phase 5+.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-checked after Phase 1 design below.*

| Principle | Status | Notes |
|---|---|---|
| I. Modular Monolith Architecture | PASS | New resources live inside the existing Rails monolith and React SPA; REST only; Postgres only; no new service, queue consumer, or datastore. |
| II. Layered Separation of Concerns | PASS | Thin `Api::V1::EndpointsController` / `Api::V1::EventSubscriptionsController`; validation and the URL-safety check live on the `WebhookEndpoint` model (a plain validator method, not yet a service object — two models' worth of logic still doesn't warrant one, per Principle X). The cursor-pagination logic, now needed by a *second* controller, is extracted into a shared `CursorPaginatable` concern (research.md §7) — this is the "at least two concrete use cases" threshold AGENTS.md requires before introducing a shared abstraction. |
| III. Strong Typing & Reusable Frontend Components | PASS | TS strict throughout; Zod schemas validate the real API's responses and this feature's forms exactly as Applications' do; reuses `DataTable`, `Sheet`, `Dialog`, `Checkbox`, `Badge`, and adds one `AlertDialog` confirmation pattern already used elsewhere in shadcn/ui, not a new component. |
| IV. REST API Consistency & Explicit Versioning | PASS | All endpoints under `/api/v1/endpoints`, `/api/v1/endpoints/:id/event_subscriptions`, `/api/v1/event_types`, and an additive field on the existing `/api/v1/applications/:id`; see `contracts/` for the full, versioned contracts and the shared error/envelope shape (unchanged from Phase 3). |
| V. Multi-Tenant Isolation & Authorization (NON-NEGOTIABLE) | PASS | Every query scoped through `Current.workspace.webhook_endpoints` / `...applications.find(...).webhook_endpoints`; cross-workspace access returns 404 identically to Phase 3 (FR-007); mandatory cross-tenant-rejection request specs per FR-029/constitution Principle IX. |
| VI. Webhook & API Security (NON-NEGOTIABLE) | PASS | Signing secrets generated with `SecureRandom`, stored only as a bcrypt (salted) hash, shown once (FR-008–FR-011) — this is the first real implementation of this principle's secret-storage half in the codebase (the Phase 3 workspace token's plaintext storage is a separate, already-documented interim seam, not touched by this feature). The "every outbound HTTP request passes through a shared safe-request layer" half of this principle does not yet apply — this feature makes zero outbound requests; it only performs the registration-time URL *shape* check that the delivery-time safe-request layer (Phase 5) will re-run in full, a split explicitly required and documented by spec FR-004. |
| VII. Idempotent, Durable, Reliable Delivery | N/A for this feature | No delivery/event processing in scope; the durability requirement that does apply (Postgres persistence surviving restart, SC-007) is satisfied by ordinary ActiveRecord persistence, same as Phase 3. |
| VIII. Observability & Failure Handling | PASS | Standard Rails request logging plus the contract's structured error codes; FR-011's secret-leak prohibition is enforced by never passing the plaintext secret to any code path other than the single serializer branch used immediately after generation/rotation (data-model.md). |
| IX. Test-First Reliability | PASS | `quickstart.md` enumerates the required automated-test entry points; `/speckit-tasks` sequences them so tests exist alongside each behavior, including the mandatory negative-case tests for isolation, unsupported-event-type rejection, and secret non-leakage. |
| X. Simplicity & Incremental, Spec-Driven Delivery | PASS | No service-object layer beyond the one newly-justified shared pagination concern; no event-type table (a Ruby constant suffices, research.md §4); no asymmetric archive!/restore! state-machine methods (the clarification answer that any status may transition directly to any other lets `update` handle every status change uniformly, simpler than Phase 3's Application); no JSON:API serializer, no roles/permissions table, no background job. |

No violations requiring justification (Complexity Tracking below records one
deliberate, newly-justified abstraction, not a violation).

**Post-Phase-1 re-check**: `data-model.md` and `contracts/` confirm the
design above holds with no new violations. Notably: `EventType` stayed a
Ruby constant (no table introduced, Principle X); `WebhookEndpoint`'s status
transitions needed no guard methods (Principle X, research.md §5); the
signing secret is bcrypt-hashed with a separate display-safe prefix column,
never the digest or plaintext, in any serialized response (Principle
VI/VIII, confirmed field-by-field in `contracts/endpoints-api.md`'s two
object shapes). No gate changed from PASS.

## Project Structure

### Documentation (this feature)

```text
specs/002-webhook-endpoints/
├── plan.md                       # This file (/speckit-plan command output)
├── research.md                   # Phase 0 output (/speckit-plan command)
├── data-model.md                 # Phase 1 output (/speckit-plan command)
├── quickstart.md                 # Phase 1 output (/speckit-plan command)
├── contracts/                    # Phase 1 output (/speckit-plan command)
│   ├── endpoints-api.md
│   ├── event-subscriptions-api.md
│   ├── event-types-api.md
│   └── applications-api-extension.md
└── tasks.md                      # Phase 2 output (/speckit-tasks command — NOT created by /speckit-plan)
```

### Source Code (repository root)

```text
backend/
├── app/
│   ├── controllers/api/v1/
│   │   ├── base_controller.rb                    # MODIFIED — include new CursorPaginatable concern's require, no behavior change
│   │   ├── applications_controller.rb            # MODIFIED — permit supported_event_types on create/update; use shared cursor concern
│   │   ├── endpoints_controller.rb                # NEW — thin: auth, params, render; mirrors applications_controller.rb
│   │   ├── event_subscriptions_controller.rb      # NEW — create/destroy only
│   │   └── event_types_controller.rb              # NEW — index only, read-only catalog
│   ├── controllers/concerns/
│   │   └── cursor_paginatable.rb                  # NEW — extracted shared cursor-pagination logic (research.md §7)
│   ├── models/
│   │   ├── application.rb                         # MODIFIED — supported_event_types validation, has_many :webhook_endpoints
│   │   ├── workspace.rb                           # MODIFIED — has_many :webhook_endpoints, through: :applications
│   │   ├── webhook_endpoint.rb                    # NEW — validations, URL-safety check, secret generation/rotation
│   │   ├── event_subscription.rb                  # NEW — validations (uniqueness, supported-type check)
│   │   └── event_type.rb                          # NEW — plain Ruby module/class holding the catalog constant, no table
│   ├── validators/
│   │   └── safe_destination_url_validator.rb       # NEW — registration-time URL safety check (research.md §2)
│   └── config/routes.rb                           # MODIFIED — add endpoints/event_subscriptions/event_types routes
├── db/migrate/
│   ├── ..._create_webhook_endpoints.rb             # NEW
│   ├── ..._create_event_subscriptions.rb           # NEW
│   └── ..._add_supported_event_types_to_applications.rb  # NEW
├── spec/
│   ├── requests/api/v1/
│   │   ├── endpoints_spec.rb                       # NEW
│   │   ├── event_subscriptions_spec.rb             # NEW
│   │   ├── event_types_spec.rb                     # NEW
│   │   └── applications_spec.rb                    # MODIFIED — supported_event_types coverage added
│   ├── models/
│   │   ├── webhook_endpoint_spec.rb                # NEW
│   │   ├── event_subscription_spec.rb              # NEW
│   │   └── application_spec.rb                     # MODIFIED
│   └── factories/
│       ├── webhook_endpoints.rb                    # NEW
│       └── event_subscriptions.rb                  # NEW
└── (unchanged) config/routes.rb namespace structure

frontend/
├── src/
│   ├── lib/
│   │   ├── api/
│   │   │   ├── endpoints.ts                        # NEW — real endpoints/subscriptions API functions
│   │   │   ├── event-types.ts                      # NEW — fetches the real catalog (replaces hardcoded list for this feature's forms)
│   │   │   ├── applications.ts                     # MODIFIED — supported_event_types in payload/response types
│   │   │   └── types.ts                            # MODIFIED — WebhookEndpoint, EventSubscription, extended Application
│   │   └── mock-engine/                            # UNCHANGED — still backs every other page
│   └── features/
│       ├── endpoints/
│       │   ├── queries.ts                          # NEW — TanStack Query hooks, mirrors features/applications/queries.ts
│       │   ├── schemas.ts                           # NEW — real Zod form schema
│       │   ├── endpoints-page.tsx                   # MODIFIED — real data, infinite scroll, search/filter
│       │   ├── endpoint-form-sheet.tsx               # MODIFIED — application select, event multiselect scoped to app's supported types, real validation
│       │   ├── endpoint-detail-sheet.tsx             # NEW — view/edit/enable-disable/archive/rotate-secret, confirmation dialogs
│       │   └── subscribed-events-list.tsx            # MODIFIED — add/remove interactions, not display-only
│       └── applications/
│           └── application-detail-sheet.tsx          # MODIFIED — supported-event-types editor section; lists the application's endpoints
└── e2e/
    └── webhook-endpoints.spec.ts                     # NEW
```

**Structure Decision**: Existing "web application" layout (`backend/` +
`frontend/`) is reused as-is, identical to Phase 3. The one structural
addition beyond "more files in the same places" is the `CursorPaginatable`
concern, justified in Constitution Check / research.md §7 because a second
controller now needs the exact same cursor logic Phase 3 wrote inline.

## Complexity Tracking

> One deliberate addition is recorded here — not a constitution violation,
> but documented per Principle X's requirement that added complexity be
> justified rather than silently introduced.

| Addition | Why Needed | Simpler Alternative Rejected Because |
|---|---|---|
| `CursorPaginatable` controller concern | `EndpointsController#index` needs the identical cursor-encode/decode/limit-clamp logic `ApplicationsController#index` already has inline. AGENTS.md: "don't add abstractions until there are at least two concrete use cases" — this is now the second. | **Copy-paste the same ~15 lines into `EndpointsController`**: rejected — the two copies would drift the first time either list gains a new filter or the cursor format changes, the exact duplication-rot Principle II/X warn against once a second real call site exists. **A full pagination gem (e.g. `pagy`, `kaminari`)**: rejected — neither is installed, and introducing one is unjustified for logic that already works and fits in ~15 lines; would violate the dependency-management guideline against adding a dependency for something already solved in-house. |
