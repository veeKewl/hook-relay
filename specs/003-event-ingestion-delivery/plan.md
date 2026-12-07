# Implementation Plan: Event Ingestion & Asynchronous Webhook Delivery

**Branch**: `003-event-ingestion-delivery` | **Date**: 2026-12-07 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/003-event-ingestion-delivery/spec.md`

**Note**: This template is filled in by the `/speckit-plan` command; its definition describes the execution workflow.

## Summary

Add the event-publishing/delivery engine to the existing Rails monolith: a
new `Event`/`Delivery`/`DeliveryAttempt` persistence layer, an
`ApplicationApiKey` credential for the publish endpoint, an additive
encrypted signing-secret field on `WebhookEndpoint`, and one new Sidekiq job
(`DeliveryJob`) that performs the signed, SSRF-safe outbound HTTP call.
Subscription matching and delivery-record creation run **synchronously**
inside the publish request's own database transaction (not as a separate
background fan-out step) — this is the simplest way to make "persisted
before dispatch" literally true, removes an entire class of fan-out-retry
duplication risk, and is cheap enough to keep publish latency well under
SC-001's 500ms bound, since it is bounded DB work with no external calls.
The only thing that crosses into the background is the one, per-endpoint
outbound HTTP attempt. Durability of "created but not yet dispatched" work
(the "database-to-queue reliability problem") is handled by treating the
`deliveries` table itself as the outbox: a delivery's `pending` status *is*
its outbox entry, and a lightweight in-process sweeper thread — started
once per Sidekiq server process, polling Postgres directly on a timer, not
depending on Redis to keep running — re-enqueues anything still `pending`
past a short grace period or `processing` past a staleness threshold, up to
the 2-attempt cap (spec FR-021). No outbox table, no `sidekiq-cron`, no new
infrastructure. The local test receiver (User Story 8) is a second,
minimal Ruby/WEBrick HTTP server (one dependency, the `webrick` gem) in its own Docker Compose
service (`dev` profile, opt-in), reachable only on the internal compose
network and never started in a production image — this keeps HookRelay's
own SSRF allow-list exception narrow (one named host, nothing of
HookRelay's own) and lets the receiver verify signatures exactly the way a
real external receiver would (it is handed the plaintext secret once, like
any integrator, never given database access).

## Technical Context

**Language/Version**: Ruby 3.4.13 (backend, Rails 8.1.4.1) / TypeScript 5.7
+ React 19 (frontend, Vite 6) — unchanged from Phases 3–4. The local test
receiver (User Story 8) is a small, standalone Ruby script, same Ruby
version, with exactly one dependency (`webrick` — removed from Ruby's
standard library as of Ruby 3.0, confirmed on this project's Ruby 3.4.13;
`openssl`/`json`/`socket` remain stdlib), pinned in its own `Gemfile`
separate from `backend/Gemfile`.

**Primary Dependencies**: Backend — no new gems added to `backend/Gemfile`.
`faraday` (already present, unused until now) is **not** used for the one
outbound delivery client — research.md §7 found that Faraday's bundled
adapter cannot pin a connection to a pre-resolved IP while independently
controlling the Host header and TLS SNI name, a capability the TOCTOU
design requires and only `Net::HTTP` itself exposes (`#ipaddr=`); this is
recorded as a deliberate, explicit deviation from "preferably Faraday," not
a silent one — Faraday remains the project's convention for any other
outbound HTTP need. Reuses `bcrypt` (unchanged, for `WebhookEndpoint`'s
existing secret hash/prefix display fields) and Rails 8's built-in **Active
Record Encryption** (no gem; environment-specific keys, research.md §4) for
`WebhookEndpoint`'s new signing-secret field only. `ApplicationApiKey`
storage uses neither bcrypt nor Active Record Encryption — a random
per-row salt plus `SHA256` digest, looked up by an embedded, non-secret
lookup id (research.md §6); no new gem for that either (Ruby's `Digest`/
`SecureRandom`/`ActiveSupport::SecurityUtils` are already available).
Frontend — already-installed `@tanstack/react-query` (`useQuery` with
`refetchInterval` for live delivery-status updates, `useInfiniteQuery` for
Events/Deliveries lists, mirroring Applications/Endpoints), `react-hook-form`
+ `zod`, existing shadcn/ui components; no new frontend dependency.

**Storage**: PostgreSQL — three new tables (`events`, `deliveries`,
`delivery_attempts`), one new table for the publish credential
(`application_api_keys`), and one new encrypted column on the existing
`webhook_endpoints` table. No new datastore; Redis/Sidekiq are reused
exactly as already provisioned (see `compose.yaml`).

**Testing**: Backend — RSpec request specs + model specs, FactoryBot
factories, WebMock (no real network, already the default). A dedicated
`Delivery::SafeRequestSpec`/service-level spec exercises SSRF rejection with
stubbed DNS resolution rather than real sockets. Frontend — Vitest + React
Testing Library, Playwright for the end-to-end publish → match → deliver →
inspect journey. That Playwright spec is the one place in this feature that
intentionally makes a *real* outbound HTTP call — Sidekiq, running in the
compose stack, really delivers to the real local test receiver service —
exactly mirroring how `e2e/webhook-endpoints.spec.ts` already runs against
the real Rails backend rather than the mock engine; the constitution's "no
real outbound HTTP requests in tests" governs the backend's own automated
suite (RSpec/WebMock), not this full-stack, docker-network-internal
integration check, which is the entire point of User Story 8.

**Target Platform**: Linux server (Rails API + Sidekiq worker process) and
the browser (React SPA) — no new platform. The local test receiver runs as
an additional, `dev`-profile-only Linux container in the same compose
stack.

**Project Type**: Web application (existing `backend/` + `frontend/`
structure; "Option 2", same as Phases 3–4), plus one new, minimal,
standalone service directory for the local test receiver.

**Performance Goals**: Publish-and-accept responds in well under 500ms
(SC-001) — subscription matching and delivery-record creation are bounded,
indexed DB operations inside the request's own transaction, with zero
external calls; the outbound HTTP attempt itself never runs in that
request path (FR-011, US4-S7).

**Constraints**: Every delivery's destination MUST be re-validated for SSRF
safety at send time, independent of registration-time validation (FR-044 ff);
no signing secret, API key, or workspace token value may appear in a log or
error response (FR-029, FR-036, FR-056); a delivery record MUST NOT exceed 2
total attempts (FR-021); outbound requests enforce a connect timeout (5s)
and total-request timeout (10s), with no automatic redirect-following; every
other existing page/flow (Applications, API docs other than the one example
being replaced) continues to function unchanged (FR-038) — this feature
only migrates `frontend/src/features/events` and
`frontend/src/features/deliveries` off the mock engine, adds
`frontend/src/features/api-keys`'s real wiring, adds the Documentation
page's updated signature example and publishing description, adds one
additive `needs_secret_rotation` display to Endpoints, and adds an explicit
"demo data" label to Failed Deliveries and Overview (FR-042) — both of
which keep reading the mock engine otherwise, unaffected.

**Scale/Scope**: Four new backend tables, one new encrypted column, ~11 new
REST routes (ingestion, workspace-scoped events/deliveries read, dashboard
test-publish, API key CRUD), one new Sidekiq job plus its in-process
sweeper thread, one new minimal standalone receiver service, three frontend
feature folders migrated/wired (`events`, `deliveries`, `api-keys`), and one
Documentation page update. Explicitly excludes configurable retry policies,
backoff, dead-letter handling, and manual/bulk replay (spec scope
boundary) — those are Phase 6+.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-checked after Phase 1 design below.*

| Principle | Status | Notes |
|---|---|---|
| I. Modular Monolith Architecture | PASS | New tables and the one new job live inside the existing Rails monolith; REST only; Postgres is still the single source of truth (the `deliveries` table doubles as the durable outbox — no separate outbox table, no Kafka/RabbitMQ, per spec's explicit instruction); Redis/Sidekiq reused exactly as provisioned. The local test receiver is a second, intentionally minimal process, gated to a non-default compose profile, excluded from any production image — it does not become a second "service" in the architectural sense (no shared database, no internal API call into it). |
| II. Layered Separation of Concerns | PASS | Thin controllers (`Api::V1::EventsController` for ingestion/read, `Api::V1::Applications::EventsController` for the dashboard's test-publish, `Api::V1::ApplicationApiKeysController`); all publish/match/dispatch logic lives in plain Ruby service objects (`Events::Publisher`, `Deliveries::Dispatcher`, `Deliveries::SafeRequestClient`), not in controllers or models; `DeliveryJob` is a thin Sidekiq wrapper calling the dispatcher service — webhook delivery stays entirely in background work, never inline in the request/response cycle (FR-011, US4-S7). |
| III. Strong Typing & Reusable Frontend Components | PASS | TS strict throughout; Zod schemas validate the real `events`/`deliveries`/`application-api-keys` API responses and the publish-test-event form exactly as prior phases' resources do; reuses `DataTable`, `Sheet`, `Dialog`, `Badge`, `AlertDialog`; the one new UI pattern — a `useQuery` with a short `refetchInterval` that stops once a delivery reaches a terminal status — is a conventional TanStack Query usage, not a new abstraction. |
| IV. REST API Consistency & Explicit Versioning | PASS | All new routes under `/api/v1`; see `contracts/` for the full, versioned request/response shapes and the shared error envelope (unchanged). The split between `POST /api/v1/events` (API-key auth) and `GET /api/v1/events`, `GET /api/v1/events/:id`, `POST /api/v1/applications/:application_id/events` (workspace-token auth) is additive, not a breaking change to any existing route. |
| V. Multi-Tenant Isolation & Authorization (NON-NEGOTIABLE) | PASS | `events` and `deliveries` carry `application_id` directly (not only reachable transitively through a join) specifically so every scoped query and list index is a direct, first-class foreign-key scope, never an incidental join; every query routed through `Current.workspace.applications...` / the authenticated `ApplicationApiKey`'s own `application`; cross-workspace/cross-application access responds "not found," identically to Phases 3–4; mandatory cross-tenant-rejection request specs per FR-057. |
| VI. Webhook & API Security (NON-NEGOTIABLE) | PASS | `ApplicationApiKey` is stored as a genuine salted hash (a random per-key salt plus a `SHA256(salt + secret)` digest — research.md §6 explains why this, not bcrypt, is used here and why it still satisfies "salted hash, never plaintext or reversibly encrypted"), shown once; `WebhookEndpoint`'s new signing-secret field uses Rails' built-in Active Record Encryption (encrypted at rest, never plaintext, decryptable only by the delivery pipeline — research.md §4), a narrow, explicitly documented amendment to Phase 4's FR-008. Every outbound delivery passes through one shared `Deliveries::SafeRequestClient` that resolves DNS itself, rejects an unsafe resolved IP, connects to that exact validated IP (not a second, separate lookup), never auto-follows a redirect, and enforces connect/total timeouts — the single shared layer the constitution requires, now actually built (Phase 4 only built the registration-time half). |
| VII. Idempotent, Durable, Reliable Delivery | PASS | Publish idempotency via a unique `(application_id, idempotency_key)` index plus a type/payload comparison on conflict, isolated in its own nested transaction so a conflict never aborts the outer publish transaction (FR-008–FR-010, research.md §5); unique delivery-record creation via a unique `(event_id, webhook_endpoint_id)` index (FR-013); worker-execution deduplication via `claim`'s single atomic, conditional status-transition update plus a `current_attempt_id` fencing token, so a late-finishing stale attempt can never overwrite a newer one (research.md §2); every accepted event and delivery record is committed before any Sidekiq enqueue is attempted (FR-016); at-least-once, never exactly-once, is documented for integrators (FR-055). `claim`'s own `WHERE attempts_count < 2` is what bounds every delivery to at most 2 attempts (FR-021) — the sweeper only decides *when* to trigger a `DeliveryJob` run, never performs a claim itself (research.md §3), and Sidekiq's own `retry:` is disabled (`retry: 0`) so it cannot add uncounted extra tries. |
| VIII. Observability & Failure Handling | PASS | Every delivery attempt is logged with structured context (application, endpoint, event, attempt number, outcome, error category — FR-056) built from an explicit field allow-list, never a raw model `inspect` (research.md §9), and recorded on the attempt row itself; `retry: 0` routes a raised exception in `DeliveryJob` to Sidekiq's dead-set, giving it visibility there too, while staleness-triggered recovery (not Sidekiq retry) handles the normal "stuck in processing" path; no secret or credential ever appears in that structured log. |
| IX. Test-First Reliability | PASS | `quickstart.md` enumerates the required automated-test entry points; `/speckit-tasks` sequences backend request/model/service specs, frontend component/hook tests, and the one real-network Playwright e2e journey (its deliberate exception to "mock outbound HTTP," explained above and in research.md §10) alongside each behavior. |
| X. Simplicity & Incremental, Spec-Driven Delivery | PASS | No outbox table (the `deliveries` table itself serves that role); no new background-scheduling gem (`sidekiq-cron` rejected — the in-process sweeper thread needs no new dependency, research.md §3); synchronous fan-out removes an entire async-retry-duplication design dimension the spec's own edge cases anticipated might be needed; the local test receiver is deliberately the smallest thing that can prove the pipeline — stdlib-only, no framework. The one genuinely new piece of shared infrastructure (`Deliveries::SafeRequestClient`) is justified below (Complexity Tracking) because it is required by two real call sites (delivery-time SSRF re-validation and the existing registration-time validator refactored to share its IP-range logic) and by Principle VI's explicit "single shared layer" requirement. |

No violations requiring justification beyond the one recorded abstraction in
Complexity Tracking below (an extraction, not a new risk).

**Post-Phase-1 re-check**: `data-model.md` and `contracts/` confirm the
design above holds with no new violations. Notably: the claim/complete/
force-fail algorithm (research.md §2, data-model.md "Concurrency summary")
is fully expressed in plain, atomic `update_all` calls — no optimistic-
locking gem, no state-machine gem (Principle X) — and every completion
write gates the `Delivery`'s own status update on its attempt-row update
having actually taken effect, closing a terminal-status-reversal gap found
during this plan's own review (FR-033); the `ApplicationApiKey` lookup-id/
salted-digest scheme (`contracts/application-api-keys-api.md`) needed no
new column beyond the three it's documented with; the oversized-payload
response is `413` (`contracts/events-api.md`), kept distinct from `422`'s
validation failures throughout. No gate changed from PASS.

## Project Structure

### Documentation (this feature)

```text
specs/003-event-ingestion-delivery/
├── plan.md                       # This file (/speckit-plan command output)
├── research.md                   # Phase 0 output (/speckit-plan command)
├── data-model.md                 # Phase 1 output (/speckit-plan command)
├── quickstart.md                 # Phase 1 output (/speckit-plan command)
├── contracts/                    # Phase 1 output (/speckit-plan command)
│   ├── events-api.md
│   ├── deliveries-api.md
│   ├── application-api-keys-api.md
│   ├── endpoints-api-extension.md    # the additive `needs_secret_rotation` field (FR-031)
│   └── webhook-delivery-contract.md
└── tasks.md                      # Phase 2 output (/speckit-tasks command — NOT created by /speckit-plan)
```

### Source Code (repository root)

```text
backend/
├── app/
│   ├── controllers/api/v1/
│   │   ├── event_ingestion_controller.rb            # NEW — POST only, API-key auth, NOT `include AuthenticatesWorkspace`
│   │   ├── events_controller.rb                     # NEW — GET index/show, workspace auth
│   │   ├── application_api_keys_controller.rb        # NEW — create/index/destroy, workspace auth, nested under /applications/:application_id
│   │   ├── deliveries_controller.rb                  # NEW — GET index/show, workspace auth
│   │   ├── endpoints_controller.rb                   # MODIFIED — serialize additive `needs_secret_rotation` (contracts/endpoints-api-extension.md)
│   │   └── applications/
│   │       └── events_controller.rb                  # NEW — POST (dashboard test-publish), workspace auth, nested under /applications/:application_id
│   ├── controllers/concerns/
│   │   ├── authenticates_application_api_key.rb       # NEW — mirrors authenticates_workspace.rb; sets Current.application
│   │   └── cursor_paginatable.rb                      # MODIFIED — add a `direction: :desc` option (Events/Deliveries list newest-first; existing callers default to the current ascending behavior, unchanged)
│   ├── models/
│   │   ├── event.rb                                  # NEW
│   │   ├── delivery.rb                               # NEW — `claim`/`force_fail_if_exhausted` (research.md §2)
│   │   ├── delivery_attempt.rb                       # NEW
│   │   ├── application_api_key.rb                     # NEW — generate/verify, lookup-id + salted digest
│   │   ├── webhook_endpoint.rb                        # MODIFIED — `encrypts :signing_secret_ciphertext`; creation and rotation both populate it; `#needs_secret_rotation?`
│   │   ├── application.rb                             # MODIFIED — has_many :events, :application_api_keys
│   │   └── current.rb                                 # MODIFIED — add `:application` attribute
│   ├── services/
│   │   ├── events/publisher.rb                        # NEW — validate, idempotency (nested `requires_new: true` transaction, research.md §5), synchronous fan-out, enqueue
│   │   └── deliveries/
│   │       ├── dispatcher.rb                          # NEW — orchestrates claim → SafeRequestClient → record outcome (research.md §2)
│   │       ├── safe_request_client.rb                  # NEW — shared SSRF-safe, TOCTOU-safe, monotonic-deadline outbound HTTP (Net::HTTP directly, research.md §7–§8)
│   │       ├── signer.rb                               # NEW — HMAC-SHA256 canonical signing
│   │       └── sweeper.rb                              # NEW — polls and enqueues/force-fails; never claims directly (research.md §3)
│   ├── validators/
│   │   └── safe_destination_url_validator.rb           # MODIFIED — delegates IP-range logic to a shared module also used by SafeRequestClient
│   ├── jobs/
│   │   └── delivery_job.rb                            # NEW — `sidekiq_options retry: 0`, args: delivery_id only
│   └── lib/
│       └── destination_safety.rb                       # NEW — shared CIDR denylist + scheme/host checks (research.md §7)
├── config/
│   ├── routes.rb                                       # MODIFIED — add events/event_ingestion/deliveries/application_api_keys routes
│   ├── environments/
│   │   └── test.rb                                     # MODIFIED — literal fixed Active Record Encryption keys (research.md §4)
│   ├── initializers/
│   │   ├── sidekiq.rb                                  # MODIFIED — start/stop the sweeper thread on server startup/shutdown
│   │   └── filter_parameter_logging.rb                  # MODIFIED — add `:key_digest` (research.md §9)
│   └── credentials.yml.enc                              # MODIFIED (via `bin/rails db:encryption:init`, dev/prod only) — AR Encryption keys
├── db/migrate/
│   ├── ..._create_events.rb                            # NEW
│   ├── ..._create_deliveries.rb                        # NEW
│   ├── ..._create_delivery_attempts.rb                  # NEW
│   ├── ..._create_application_api_keys.rb               # NEW
│   └── ..._add_signing_secret_ciphertext_to_webhook_endpoints.rb  # NEW
├── spec/
│   ├── requests/api/v1/
│   │   ├── event_ingestion_spec.rb                      # NEW
│   │   ├── events_spec.rb                               # NEW — workspace-scoped read
│   │   ├── applications/events_spec.rb                  # NEW — dashboard test-publish
│   │   ├── deliveries_spec.rb                           # NEW
│   │   ├── application_api_keys_spec.rb                  # NEW
│   │   └── endpoints_spec.rb                            # MODIFIED — asserts `needs_secret_rotation` on existing/new/rotated endpoints
│   ├── models/
│   │   ├── event_spec.rb, delivery_spec.rb, delivery_attempt_spec.rb, application_api_key_spec.rb  # NEW
│   │   └── webhook_endpoint_spec.rb                     # MODIFIED — creation and rotation both populate the new secret field
│   ├── services/
│   │   ├── events/publisher_spec.rb                     # NEW — includes a concurrent-request idempotency-race test
│   │   └── deliveries/
│   │       ├── dispatcher_spec.rb, safe_request_client_spec.rb, signer_spec.rb, sweeper_spec.rb  # NEW — safe_request_client_spec stubs DNS, never opens a real socket
│   ├── jobs/delivery_job_spec.rb                        # NEW — includes the "stale, attempts_count == 2" force-fail path and the "still fresh, re-executed" no-op path
│   └── factories/
│       ├── events.rb, deliveries.rb, delivery_attempts.rb, application_api_keys.rb  # NEW
└── (unchanged) config/routes.rb namespace structure

dev-webhook-receiver/                                    # NEW — minimal standalone Ruby app, one dependency (`webrick` — removed from stdlib since Ruby 3.0, confirmed)
├── Gemfile / Gemfile.lock                                # pins `webrick`; nothing else
├── Dockerfile
├── receiver.rb                                           # HTTP server + signature verification (shared logic with webhook-delivery-contract.md's reference snippet) + /_control/secret, /_control/respond_with, /_control/last
└── README.md                                             # how a developer points an endpoint at it and posts its just-revealed secret to /_control/secret

compose.yaml                                              # MODIFIED — adds the `dev-webhook-receiver` service (`profiles: [dev]`, `ports: ["4567:4567"]`); gives the `sidekiq` service an explicit `-c` concurrency flag and bumps its `RAILS_MAX_THREADS` to that value plus 1 (research.md §3 — the two are decoupled on purpose, since Sidekiq otherwise defaults concurrency from the same env var `database.yml` reads for pool size)
.env.example                                              # MODIFIED — adds `DEV_WEBHOOK_RECEIVER_HOSTS` (development-only, research.md §10)

frontend/
├── src/
│   ├── lib/
│   │   ├── api/
│   │   │   ├── events.ts                               # NEW
│   │   │   ├── deliveries.ts                            # NEW
│   │   │   ├── application-api-keys.ts                   # NEW
│   │   │   └── types.ts                                 # MODIFIED — Event, Delivery, DeliveryAttempt, ApplicationApiKey (real); adds `needs_secret_rotation: boolean` to the existing WebhookEndpoint type/Zod schema (contracts/endpoints-api-extension.md)
│   │   └── mock-engine/                                  # UNCHANGED — still backs Failed Deliveries, Overview
│   └── features/
│       ├── events/
│       │   ├── queries.ts, schemas.ts                     # NEW
│       │   ├── events-page.tsx                            # MODIFIED — real data, infinite scroll
│       │   ├── event-detail-sheet.tsx                      # NEW — payload + resulting deliveries
│       │   └── publish-event-dialog.tsx                    # MODIFIED — real publish via dashboard test-publish route
│       ├── deliveries/
│       │   ├── queries.ts                                 # NEW — includes the polling `useQuery` for an open delivery
│       │   ├── deliveries-page.tsx                         # MODIFIED — real data
│       │   ├── delivery-detail-sheet.tsx                    # MODIFIED — real attempts, live-updating status
│       │   └── attempt-timeline.tsx                        # MODIFIED — real DeliveryAttempt[]
│       ├── api-keys/
│       │   ├── queries.ts, schemas.ts                       # NEW
│       │   ├── api-keys-page.tsx                            # MODIFIED — real data
│       │   └── create-api-key-dialog.tsx                     # MODIFIED — real create, show-once secret
│       ├── endpoints/
│       │   └── endpoint-detail-sheet.tsx                     # MODIFIED — surfaces `needs_secret_rotation` (contracts/endpoints-api-extension.md, FR-031)
│       ├── failed-deliveries/
│       │   └── failed-deliveries-page.tsx                    # MODIFIED — adds/confirms an explicit "demo data" label only (FR-042); still reads the mock engine, otherwise untouched
│       ├── overview/
│       │   └── overview-page.tsx                             # MODIFIED — same "demo data" labeling as above (FR-042); still reads the mock engine, otherwise untouched
│       └── documentation/
│           └── documentation-page.tsx                       # MODIFIED — versioned signature example, updated publishing description
└── e2e/
    └── event-delivery.spec.ts                             # NEW — the one real-outbound-HTTP journey (research.md §10)
```

**Structure Decision**: Existing "web application" layout (`backend/` +
`frontend/`) is reused as-is. One new top-level directory,
`dev-webhook-receiver/`, holds the local test receiver as its own minimal
service — deliberately outside `backend/` so it cannot accidentally gain
access to the Rails app's database, credentials, or models, which is the
property that makes it a credible stand-in for a real external integrator
(research.md §10). It is added to `compose.yaml` under a `dev` Compose
profile (`docker compose --profile dev up`), never started by the default
`docker compose up`, and is not referenced by any production Dockerfile.

## Complexity Tracking

> One deliberate extraction is recorded here — not a constitution
> violation, but documented per Principle X's requirement that added
> complexity be justified rather than silently introduced.

| Addition | Why Needed | Simpler Alternative Rejected Because |
|---|---|---|
| `DestinationSafety` shared module (scheme/host/CIDR checks) | Both `SafeDestinationUrlValidator` (registration-time, Phase 4) and the new `Deliveries::SafeRequestClient` (delivery-time, this phase) need the identical "is this scheme/host/resolved-IP safe" logic — this is the second real call site the constitution's own Principle VI anticipates ("a single, shared safe-request layer"). | **Leave the Phase 4 validator's logic private and duplicate the CIDR/scheme checks in the new delivery-time client**: rejected — the two copies would drift the first time either gains a new denylisted range (e.g. an added cloud-metadata CIDR), which is exactly the duplication-rot Principle II/X warn against, and is also the literal thing Principle VI's "single shared layer" phrase forbids. **A standalone gem for SSRF-safe HTTP (e.g. a Faraday SSRF-filter middleware)**: rejected — none is a stable, actively-maintained dependency that also supports the specific TOCTOU "connect to the exact validated IP" requirement (FR-046) HookRelay needs; writing the ~60-line shared module in-house is simpler and fully auditable. |
