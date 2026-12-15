# Implementation Plan — Phase 7 Production Readiness & Public Portfolio Deployment

**Feature** — `006-production-portfolio-release` | **Checkout** — `main` | **Date** — 2026-12-09

**Input** — [Phase 7 specification](spec.md)

## Summary

Make the existing HookRelay monolith deployable and verifiable on a small Linux VM using a separate production Docker Compose project. Phase 7A completes the local security, operational, recovery, and performance gates. Phase 7B adds the isolated demo, release documentation, and gated live verification. Build the demo from the same React component source against a browser-local synthetic adapter, with a separately built static artifact and no runtime route to Rails. Allow public webhook ingestion solely on the integration hostname, authenticated by application keys. Put all real dashboard, management, and operational access behind the private operator boundary.

Use one OCI Ampere A1 VM only if the tenancy and measured operating envelope qualify. The manual release is the sole deployment path. Phase 7 implementation and validation start on isolated infrastructure. Deployment, provider mutations, and live integration require separate owner authorization and credentials.

## Technical Context

| Area | Design |
| --- | --- |
| Backend | Existing Rails 8.1 / Ruby 3.4 API, PostgreSQL 17, Redis 7 and Sidekiq. Keep Net::HTTP shared sender, existing signing contract and durable scheduling/recovery. |
| Frontend | React 19 / strict TypeScript / Vite / pnpm. Reuse TanStack Query, Zod, and existing UI components. Produce two static builds with fixed live and demo adapters and disjoint origins. |
| Production package | Separate `production/compose.yaml` with Caddy edge, web, worker, PostgreSQL, Redis, and static demo/operator assets. The migration and recovery commands use the same pinned backend artifact. Dedicated project and data mounts for production, with a distinct project and loopback bindings for rehearsal. |
| Public perimeter | Caddy serves a demo hostname with static files only. A second public hostname allows exactly the documented method/path for the application-key publish endpoint. Private operator traffic enters via an SSH-forwarded loopback HTTPS listener. Use a host-only private CA and scoped trust for rehearsal and operator access. |
| Persistence | PostgreSQL owns data, identity/session state, quotas, audit, idempotency and dispatch intent. Redis serves the Sidekiq queue only. Encrypted daily PostgreSQL backups are stored off-host. |
| Test stack | RSpec/FactoryBot/WebMock, RuboCop, Brakeman, bundler-audit, TypeScript, ESLint, Prettier, Vitest, Playwright and pnpm audit. CI verifies production images and runs a smoke suite with disposable secrets. Automated webhook transport is stubbed. Manual local failure and benchmark drills use isolated controlled receivers. |
| Initial profile | 2 vCPU / 12 GB VM, 5 accepted events/s for 10 minutes with up to two subscribed endpoints/event and a 10 events/s burst for 30 seconds. Include a near-limit body scenario and fixtures with 10,000 deliveries and 30,000 attempts. The thresholds in SC-004–SC-008 are acceptance targets, with observations recorded by implementation. |
| Production targets | Linux ARM64 first if OCI A1 passes build and boot checks. Linux AMD64 build and runnable smoke coverage where feasible. Image promotion uses digests and a reviewed source revision. |
| Boundaries | Single region and VM, invite-only private operator access via maintainer provisioning, no required paid services or domain, no cloud provisioning or automatic deployment in this workflow. |

## Constitution Check

| Principle | Pre-research and post-design disposition |
| --- | --- |
| I, II, X | Pass. Keep one Rails API and shared React source. Worker is the existing Sidekiq process. PostgreSQL remains durable authority and quota store. Thin controllers delegate to existing service boundaries. |
| III | Pass. Preserve strict TypeScript and Zod response/input validation. Existing feature components consume mode-specific adapters. Demo state stays visitor-local and separate from TanStack Query's real data cache. |
| IV | Pass. Preserve live machine publish v1 and signing wire contracts. Any breaking operator filter correction or expired-history representation uses an explicitly versioned contract. Never leave a non-compliant legacy permission path exposed in production. |
| V, VI | Pass. Route and action authorization is mandatory in addition to private ingress. Workspace and application scopes remain explicit. Detailed infrastructure diagnostics require a separately maintained, live-checked maintainer grant. Service probes expose only minimal status. Existing shared outbound transport is verified on every attempt path. Server-only secrets, CSRF/origin checks, and private edge restrictions get negative coverage. |
| VII, VIII | Pass. Preserve database-first acceptance, bounded retries, due-work sweeps and send ownership. Keep 90-day idempotency independent of payload cleanup. Record unknown receiver outcomes and structured, redacted operational evidence. |
| IX | Pass. Require request, domain, frontend and critical browser coverage plus production build and operations rehearsals. Automated tests make zero real outbound webhooks. |
| Operational constraints and governance | Pass. Migration expansion and evidence precede cleanup. Use scoped Docker, gate merges on existing scans and new build/smoke verification, record significant decisions, and keep manual production authorization separate. No constitution exception required. |

## Project Structure

### Documentation

```text
specs/006-production-portfolio-release/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
└── contracts/
    ├── access-and-demo.md
    ├── deployment.md
    └── recovery-and-retention.md
```

### Implementation locations

```text
backend/
├── app/controllers/        # Versioned operator session and existing API boundaries
├── app/models/             # Operators, sessions, memberships, publish receipts
├── app/services/           # Authorization, quotas, retention, existing delivery workflow
├── config/                 # Production validation, logging, web and worker settings
├── db/migrate/             # Expand and backfill in reviewable batches
├── lib/tasks/              # Maintainer provisioning, recovery and diagnostics
└── spec/                   # Request, service, model and job coverage
frontend/
├── src/features/           # Shared dashboard, private sign-in and demo controls
├── src/lib/                # Runtime-specific adapters and existing mock engine
└── e2e/                   # Live, local production and simulation coverage
production/                # Separate Compose, Caddy, operations examples and checks
.github/workflows/         # Existing CI plus verification and image publication only
docs/decisions/            # Rationale for major technical choices
```

Extend the existing codebase along its current feature and service boundaries. Keep the development `compose.yaml`, `Makefile`, port mappings, and opt-in receiver behavior intact. Use release-scoped configuration and names, with project-scoped operations for every rehearsal.

## Delivery sequence and delegation

| Order | Workstream | Ownership and dependencies | Exit evidence |
| --- | --- | --- | --- |
| 7A.1 | Inventory, auth, ingress authorization, and signing/egress audit | Agent A owns backend authorization/authentication and negative request tests. Root freezes API, model, and route contracts first. | Operator provisioning/session lifecycle passes. Foreign scope, public management routing, secret redaction, and every send path are covered. |
| 7A.2 | Durable admission, idempotency, retention, and recovery | Agent B owns publisher, receipts, quotas, retention, and delivery tests. Coordinate overlapping routes and migrations with Agent A; reserve migration timestamps and serialize schema dumps. | Existing delivery semantics pass, purge and expiry preserve protected work, and controlled failure matrix and restore drill pass. |
| 7A.3 | Production stack, CI, health, and operations | Agent C owns `production/` and CI. Root integrates health/telemetry seams with Agents A/B and validates full-stack operations. Begin isolated build work alongside 7A.1/7A.2. | Images and startup, shutdown, port isolation, backup/restore, rollback, and monitoring pass on the rehearsal topology. |
| 7A.4 | Local release readiness | Root runs complete QA and security gates, runs the bounded benchmark, reconciles findings, and records evidence against FR-001–FR-021, FR-027 and FR-028. | Candidate is locally deployable with all locally testable results recorded. An independent-failure-domain restore is required to mark Phase 7A fully passed; a same-host rehearsal leaves that criterion pending. |
| 7B.1 | Demo and public portfolio documentation | After the local Phase 7A checkpoint, even if the off-host criterion is pending, reuse an available agent slot for frontend-only demo and browser tests. Pair with the root on operator sign-in integration and release documentation. | Full anonymous and private journeys pass, including browser isolation, quota/reset, docs examples, and sample screenshots. |
| 7B.2 | Manual deployment and release | Root prepares the release decision and hands cloud steps to an explicitly authorized operator. Agent assignments are for local work only. | Apply the manual runbook on the approved host with public traffic gated. Close all remaining Phase 7A evidence, including any off-host restore gap, before public launch. Verify public/private separation and one authorized signed delivery. |

Use inherited or lower-capability agents for disjoint implementation paths. Review their changes before merging shared contracts, migrations, and final validation. Produce the detailed dependency-ordered task list with `$speckit-tasks` before editing implementation code.

## Verification status and decision gates

| Evidence | Status at planning |
| --- | --- |
| Source review | Confirmed interim workspace-token auth, existing publish-key hashing, shared Net::HTTP sender, database-backed dispatch, mock engine, development Compose, and Phase 6 verification records. [Repository baseline](spec.md#repository-baseline) |
| Provider policy | Confirmed published OCI A1 allowance and storage/egress limits. Suitability depends on actual region, tenancy capacity, measured resource use, and off-host backup size. [Research](research.md) |
| Local 7A and demo results | Await implementation and execution of [rehearsal and verification](quickstart.md). Existing Phase 6 outcomes are historical evidence. |
| Cloud gates | Await explicit authorization, account capacity/quotas, approved DNS and ingress policy, off-host backup access, target-run evidence, and approved HTTPS receiver. [Manual release](contracts/deployment.md) |

## Complexity Tracking

None. The design stays within the existing stack and constitution.
