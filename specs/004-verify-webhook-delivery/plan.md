# Implementation Plan — Phase 5 Event Ingestion & Asynchronous Webhook Delivery

- **Spec Kit feature** — `004-verify-webhook-delivery`
- **Git checkout** — `main`
- **Date** — 2026-12-07
- **Input** — [Clarified specification](spec.md)

## Summary

Complete and verify the Phase 5 paths already implemented in feature 003. Keep the existing publishing and event routes, application keys, workspace authorization, endpoint subscriptions and secret rotation. Move the dashboard to a redacted v2 delivery history contract and document v1 delivery history retirement. Make input validation common to both publishing paths, keep acceptance independent of Redis, and enforce delivery ownership through PostgreSQL before any worker enters outbound transport. Complete the signed wire payload, harden the shared HTTP client, and show real terminal outcomes in open Events and Deliveries views. Automated release gates can run independently of the public smoke test.

## Technical Context

| Area | Baseline and plan |
| --- | --- |
| Languages and runtime | Ruby 3.4, Rails API 8.1, Node.js 24, TypeScript strict, React 19 |
| Primary dependencies | Active Record, Sidekiq 8.1.7, Redis 7, locked Net::HTTP 0.10.0, Zod 4, TanStack Query, existing Tailwind and shadcn/ui components |
| Storage | PostgreSQL 17, with event, delivery and attempt records as the source of truth. Redis is a recoverable work queue. Deadline processing uses a separate database-only loop inside the existing Sidekiq process |
| Test stack | RSpec, FactoryBot and WebMock, Vitest and React Testing Library, Playwright with API interception |
| Target | Existing Docker Compose development and CI setup for the Rails API, Sidekiq and React SPA |
| Performance | No destination or Redis wait on publication. Poll dispatch every five seconds, with a bounded batch and short duplicate enqueue window. Acceptance targets two-minute recovery for a ten-delivery outage batch and five-second foreground dashboard visibility |
| Limits | 256 KiB ingress, 255-byte optional key, five-second connect and ten-second total outbound budgets. No extra broker, service, dependency, retry policy, or replay flow |
| Scope | Two existing publish routes, existing event reads, versioned delivery history reads and existing screens, shared outbound transport and test receiver. Demo Overview and Failed Deliveries stay outside the work |

## Constitution Check

| Principle | Pre-research gate | Post-design review |
| --- | --- | --- |
| I, II, X — Architecture, separation, incremental scope | Reuse Rails, PostgreSQL, Sidekiq and React | Pass. Thin controllers call shared input and publication logic. A route-limited Rack byte boundary prevents pre-controller parsing and raw-body logging. The existing sweeper and worker retain separate responsibilities |
| III — Frontend data boundaries | Preserve strict types and existing components | Pass. Feature APIs validate responses and publish input with Zod. Query-driven refresh and existing styling avoid parallel stores or components |
| IV — Versioned REST | Preserve routes, success shapes and stable errors | Pass. Changes enforce the existing documented object input. Redacted delivery history is a v2 contract with its own request specs. The existing v1 history contract remains intact during a private migration window and is explicitly retired at the privacy cutover. The outbound webhook adds a JSON field and preserves the signature algorithm and existing metadata |
| V — Multi-tenant authorization | Preserve credentials and authenticated resource lookup | Pass. Workspace resources use scoped lookup, external identity comes from the bearer key, and composite foreign keys enforce tenant equality. Add negative request and persistence tests |
| VI — Webhook and API security | Pre-persistence bounds, shared safe HTTPS client, signed bytes and protected secrets | Pass. Use pinned direct transport, peer checks and TLS identity, redact diagnostics and keep production safety independent of the development receiver |
| VII — Durability and bounded execution | Commit before dispatch, preserve at-least-once execution and receiver deduplication | Pass. The existing durable scan handles Redis failure. PostgreSQL authorization and the selected unknown-outcome behavior prevent a second send while the first sender remains unconfirmed. Explicit Sidekiq policy and attempt cap apply |
| VIII, IX — Observability and verification | Machine-readable outcomes and test-first behavior | Pass. Add safe operational categories, negative cases and multi-connection concurrency tests, stub all automated outbound HTTP, and preserve separate manual smoke tests |
| Operational gates | Keep dependencies and deployment footprint consistent | Pass. Stage reversible migrations and coordinate worker rollout and API retirement. Use existing backend CI gates and add the missing frontend format, audit and Playwright gates required by the constitution. Record the recovery decision in the relevant README or project decisions during implementation |

No constitution exceptions are required. The design decisions and rejected approaches are in [research.md](research.md).

## Project Structure

### Documentation

```text
specs/004-verify-webhook-delivery/
├── spec.md
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── checklists/requirements.md
└── contracts/
    ├── events-and-deliveries-api.md
    └── outbound-webhooks.md
```

### Source Code

```text
backend/
├── app/controllers/api/v1/          # Application-key, workspace, and read boundaries
├── app/jobs/delivery_job.rb
├── app/lib/destination_safety.rb
├── app/models/                      # Event, delivery, attempt, endpoint and catalog
├── app/services/events/
├── app/services/deliveries/
├── config/initializers/
├── db/migrate/
└── spec/{requests,models,services,jobs}/
frontend/
├── src/features/{events,deliveries,documentation,endpoints}/
├── src/lib/api/
└── e2e/event-delivery.spec.ts
dev-webhook-receiver/
.github/workflows/ci.yml
```

Extend the existing slices. Keep API schema changes at the boundary that owns the event and delivery requests. Reuse the polling and presentation conventions already used by the delivery detail sheet.

## Phase 0 — Research

[Research decisions](research.md) resolve the byte validation boundary, durable handoff, send authorization and recovery bounds, direct transport, signature compatibility and dashboard verification strategy.

## Phase 1 — Design and Contracts

1. **Ingestion and storage** — Apply bounded ingress validation, wire the supported catalog and both authorized routes, enforce same-tenant references and keep publish/fan-out atomic. Use the [data model](data-model.md) and [publishing and history contract](contracts/events-and-deliveries-api.md).
2. **Dispatch and transport** — Add the send-authorization protocol and bounded recovery to the existing jobs and sweeper. Harden the shared transport and signer. Verify the [outbound contract](contracts/outbound-webhooks.md).
3. **Dashboard and verification** — Add validated polling and actual-outcome presentation, update receiver documentation, and execute the [quickstart validation](quickstart.md). Preserve the real local smoke exercise outside automated tests.

### Release sequence

1. Run the automated gates before deployment independently of receiver availability. Verify both the migration and retired states in tests.
2. Deploy v2 reads and dashboard routing in the private migration release. Verify the original v1 history, the v2 projection, and known client migration while the old writer and v1 history remain compatible.
3. Announce the cutoff, retire the two v1 history reads and disable raw receiver capture in the same privacy cutover. Never reopen legacy raw history as part of a production rollback.
4. Record the local and public smoke checks separately before declaring Phase 5 accepted.

The next Spec Kit stage is implementation.
