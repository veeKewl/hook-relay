# Implementation Plan: Phase 6 — Reliable Delivery, Automatic Retries, Manual Replay & Monitoring

**Checkout** — `main` · **Spec Kit feature** — `005-reliable-delivery` · **Date** — 2026-12-08 · **Spec** — [Phase 6](spec.md)

**Input** — The Phase 6 spec and the two decisions recorded under Clarifications.

## Summary

Extend the Phase 5 delivery row, Sidekiq worker, sweeper, and shared safe sender. Commit retry timing and replay dispatch in PostgreSQL, preserve send ownership and historical attempts, and expose new workspace-authorized delivery reads and metrics. Replace mock data on Failed Deliveries and Overview using the existing frontend design system. Use app defaults, endpoint overrides, and a policy snapshot for each new delivery.

## Technical Context

| Area | Baseline and design |
| --- | --- |
| Language and runtime | Ruby 3.4.13, Rails 8.1 API, Node.js 24, React 19 and strict TypeScript |
| Dependencies | Active Record, Sidekiq, Net::HTTP and the existing signer and destination safety layer. TanStack Query, Zod, Tailwind, shadcn/ui, and Recharts. No new runtime dependency planned. |
| Storage and target | PostgreSQL 17 for policy, delivery state, dispatch and audit. Redis 7 for Sidekiq jobs. Existing Docker Compose development and single modular monolith deployment. |
| Tests | RSpec, FactoryBot, WebMock, Vitest, React Testing Library and Playwright. Deterministic time/jitter, controlled transport stubs, and a separate opt-in local receiver run. |
| Performance | Healthy development stack targets in SC-004–006. Active views update in five seconds. In each of two history distributions over 10,000 deliveries and 30,000 attempts, 19 of 20 filtered reads render within two seconds. Ten items committed during a queue outage start within two minutes of restoration. |
| Constraints | One owner per logical delivery, no handoff or outbound HTTP inside a database transaction, no replacement without proof a previous attempt cannot send, and no deprecated raw history exposure. |
| Scope | Policy forms, automatic retry and recovery, single and bulk replay, attempt views, persisted failed deliveries and monitoring. Date ranges up to 90 days, batches up to 50 items, and existing application/workspace authentication. |

## Constitution Check

| Principle | Initial gate and post-design evidence |
| --- | --- |
| I, II, X — Monolith, layers and simplicity | Pass. Extend the existing job, services, models and feature modules. Thin controllers delegate validation and transaction work. Reuse current components and tooling. |
| III — Frontend boundaries | Pass. Zod validates new responses and policy forms. TanStack Query owns persisted data. Existing components and Recharts remain in the affected screens. |
| IV — Versioned contracts | Pass. Native five-state delivery projections use v3. During the original cycle, scheduled waits project as legacy Processing. Manual replay does not reopen the legacy terminal outcome or extend the v2 attempt array. V1 publish/event and v2 filtering agree with that projection. V1 history retirement remains in force. |
| V — Tenant isolation | Pass. Authorize targets in the authenticated workspace before processing. Application-owned replay items have same-owner constraints. Batch grouping is scoped to the workspace, including when applications differ. Request tests cover foreign identifiers and atomic unauthorized-batch rejection. |
| VI — Outbound security | Pass. Every send uses the existing protected path with current signing, bounded timeouts and no unchecked destinations. Capture only safe response metadata. Tests include denied destinations, signature rotation, and redaction. |
| VII, VIII — Reliability and observability | Pass. Database transitions and receipts are durable and fenced. Reconciliation continues independently of queue submission. Structured safe diagnostics and attempt history expose failures and recovery. Integration guidance documents receiver deduplication. |
| IX — Test-first reliability | Pass. Request, model/service, browser and regression cases are laid out in the validation guide. Preserve all existing lint, test and security gates. Exercise the local receiver separately from automated tests. |

Pre-research review found the original scope compatible with the constitution. Post-design review passed after verifying version projections, tenant constraints, and the transport-closure boundary across the artifacts. Implementation must record the delivery-semantics ADR in the README or `docs/decisions/`, and update project status and receiver documentation with the release.

## Project Structure

### Documentation (this feature)

```text
specs/005-reliable-delivery/
├── spec.md
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
└── contracts/
    ├── delivery-operations.md
    ├── retry-policies.md
    └── monitoring-and-receiver.md
```

### Source Code (repository root)

```text
backend/
├── app/controllers/api/{v1,v2,v3}/
├── app/models/
├── app/services/{deliveries,events}/
├── app/jobs/delivery_job.rb
├── config/routes.rb
├── db/
└── spec/{jobs,models,requests,services}/
frontend/
├── src/features/{applications,endpoints,events,deliveries,failed-deliveries,overview}/
├── src/lib/api/
└── e2e/
dev-webhook-receiver/
```

**Structure decision** — Keep writes under existing authorization and extend the service layer for retry decisions, replay admission and scoped reads. Reuse existing refresh, detail and publishing flows. Add only Phase 6 routes and local receiver controls.

## Delivery sequence

1. Expand storage, add scoped reads and compatibility projections, then verify legacy cutover with pending/processing fixtures.
2. Extend publisher policy snapshots, safe transport metadata, retry transitions, and stale recovery in the existing worker and sweeper. Pin transaction and race behavior with deterministic tests.
3. Add replay preview, confirmation, rate limiting and durable per-item receipts. Surface eligibility and outcomes in the shared history and Failed Deliveries views.
4. Add monitoring queries and wire Overview and Failed Deliveries to actual data. Verify filter scopes, keyboard-accessible replay confirmation, refresh and empty/error states.
5. Run controlled receiver scenarios, regression gates, and the monitoring performance sample. Document operational rollout and rollback constraints.

Use feature query keys that include normalized filters and effective scope. Refresh open views during Pending, Processing, Scheduled, and replay in progress. Invalidate related delivery, event, failure and metrics queries when replay is admitted. Refresh a failed detail when ownership clearance may change its replay eligibility, including on focus. Start with a bounded two-second foreground interval for active delivery views and verify the five-second visibility target under healthy conditions.

Design artifacts cover [research](research.md), [persistence and concurrency](data-model.md), [delivery operations](contracts/delivery-operations.md), [retry settings](contracts/retry-policies.md), [monitoring and receiver contracts](contracts/monitoring-and-receiver.md), and [release validation](quickstart.md).
