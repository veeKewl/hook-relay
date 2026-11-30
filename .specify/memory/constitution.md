<!--
Sync Impact Report
- Version change: (none) → 1.0.0 (initial ratification)
- Modified principles: n/a (first adoption; template placeholders replaced throughout)
- Added sections:
  - Core Principles I–X (Modular Monolith Architecture; Layered Separation of Concerns;
    Strong Typing & Reusable Frontend Components; REST API Consistency & Explicit Versioning;
    Multi-Tenant Isolation & Authorization; Webhook & API Security; Idempotent, Durable,
    Reliable Delivery; Observability & Failure Handling; Test-First Reliability; Simplicity &
    Incremental, Spec-Driven Delivery)
  - Technology & Operational Constraints
  - Development Workflow & Quality Gates
  - Governance
- Removed sections: none (generic example template superseded)
- Deferred TODOs: none — all placeholders resolved from AGENTS.md, PRODUCT.md, DESIGN.md, and
  the implemented backend/frontend in this repository.
- Templates requiring follow-up: none pending; `.specify/templates/plan-template.md`,
  `spec-template.md`, `tasks-template.md`, and `checklist-template.md` already reference the
  constitution generically and need no edits for this ratification.
-->

# HookRelay Constitution

## Core Principles

### I. Modular Monolith Architecture
HookRelay MUST be built and operated as a single modular monolith: one Rails API
application and one React single-page application, never split into separate
services, a GraphQL layer, or a microservice architecture. REST is the only API
style. PostgreSQL is the single source of truth for persistent application data;
Redis exists only to back Sidekiq's background job queue. Modularity is achieved
through clear internal boundaries (namespaced routes, service objects, feature
folders), not through network boundaries between services. Billing/subscriptions
and container-orchestration platforms (e.g. Kubernetes) are out of scope.
**Rationale**: a webhook relay's hard problems (ordering, retries, idempotency)
get harder, not easier, to reason about when scattered across services; a
monolith keeps the system auditable by one engineer and avoids distributed-
systems complexity the product has not earned.

### II. Layered Separation of Concerns
Every backend request path MUST separate four concerns: controllers (parameter
handling, authorization, response shaping only), business logic (plain Ruby
objects, service objects, or model methods — never controllers), persistence
(ActiveRecord models and migrations), and background work (Sidekiq jobs for
anything that is not required to complete within the request/response cycle,
most importantly webhook delivery and retries). A controller action MUST NOT
contain business logic beyond orchestrating a service/model call and rendering
its result. A model MUST NOT grow into a god object accreting unrelated
responsibilities; extract a service object once a model's non-persistence
logic exceeds a single clear responsibility.
**Rationale**: thin controllers and bounded service objects are the cheapest
way to keep a monolith testable and change-safe as it grows.

### III. Strong Typing & Reusable Frontend Components
The frontend MUST run with TypeScript strict mode enabled at all times.
`any` and `as any` MUST NOT be used to silence a type error — the underlying
type is fixed instead. Every data boundary (API responses, form input) MUST be
validated with a Zod schema rather than trusted by shape. Components are
organized by feature (`src/features/<feature>/`) and built on the existing
shadcn/ui + Tailwind CSS v4 component system and its documented design tokens
(see `DESIGN.md`); a new UI need is met by extending that system, not by
introducing a parallel component library or ad hoc styling approach.
TanStack Query is the single source of truth for server state; Zustand is
reserved for client-only state genuinely shared across components, and MUST
NOT duplicate server state.
**Rationale**: strict typing and one component system are what make a frontend
safe to extend quickly without regressions; duplicated state sources are a
recurring, avoidable class of bug.

### IV. REST API Consistency & Explicit Versioning
All API routes MUST be namespaced under `/api/v1` (or a later explicit version)
and follow consistent JSON conventions (snake_case keys, consistent
success/error envelope, standard HTTP status codes). A breaking change to an
existing endpoint's contract MUST be released under a new version namespace
(`/api/v2`, …) rather than by mutating the existing one in place; additive,
backward-compatible changes (new optional fields, new endpoints) do not require
a new version. Every endpoint MUST have a corresponding request spec that
pins its documented contract.
**Rationale**: HookRelay's own customers are developers who will build
integrations against this API; silently breaking a versioned contract breaks
trust in the product at the center of its value proposition.

### V. Multi-Tenant Isolation & Authorization (NON-NEGOTIABLE)
Every persisted resource belongs to exactly one application (tenant). Every
query, background job, and API response MUST be scoped to the authenticated
application — there is no code path that reads or writes another application's
applications, endpoints, events, deliveries, or API keys. Authorization is
checked at the controller/service boundary before any tenant-scoped data is
touched, never left to an incidental `WHERE` clause deep in a query. Any new
model holding tenant-owned data MUST include its tenant foreign key from its
first migration and MUST be covered by a request spec that asserts
cross-tenant access is rejected (HTTP 403/404, never a silent empty result
that could mask a bug).
**Rationale**: a cross-tenant data leak in a webhook platform exposes another
company's customer events and credentials; this is the single class of bug
the architecture must make structurally difficult to introduce.

### VI. Webhook & API Security (NON-NEGOTIABLE)
API keys are generated with high entropy, stored only as a salted hash (never
in plaintext or reversibly encrypted), and shown to the user once at creation
time. Every inbound event payload is validated (shape and size) before
persistence. Every outbound delivery MUST be signed (HMAC-SHA256 over the
raw request body with a per-endpoint secret) so receivers can verify
authenticity, with the signature and a timestamp sent as headers. Every
outbound HTTP request to a user-supplied destination URL MUST pass through a
single, shared safe-request layer that: resolves and re-validates the
destination's IP before connecting, rejects private/loopback/link-local/
reserved IP ranges and non-HTTP(S) schemes (SSRF prevention), enforces a
connect and total-request timeout, and never auto-follows a redirect without
re-validating the redirected destination. No code path MAY issue an outbound
webhook request through any mechanism other than that shared layer.
**Rationale**: a webhook relay that lets a user register an internal URL as a
"destination" is a generic SSRF exploit generator; this is the other class of
bug the architecture must make structurally impossible to bypass.

### VII. Idempotent, Durable, Reliable Delivery
Event publication and delivery processing MUST be idempotent: replaying the
same publish request (e.g. via a client-supplied idempotency key) or retrying
a job MUST NOT create duplicate events or duplicate successful deliveries.
HookRelay provides at-least-once delivery, not exactly-once — this guarantee
MUST be documented wherever delivery semantics are surfaced (API docs, UI),
and consumer-side idempotency (via a delivery/event ID) MUST be called out as
the receiver's responsibility. Every accepted event is durably persisted in
PostgreSQL before any delivery attempt is scheduled; a crash between
acceptance and delivery MUST NOT lose the event. All delivery attempts and
retries run as Sidekiq jobs with an explicit, bounded retry/backoff policy —
never inline in a request/response cycle, and automated tests MUST NOT make a
real outbound HTTP request (stub with WebMock on the backend; simulate
entirely client-side on the frontend).
**Rationale**: "reliable" is the product's entire value proposition; it must
be a property the architecture enforces, not an incidental behavior.

### VIII. Observability & Failure Handling
Delivery attempts, retries, and failures MUST be logged with structured,
machine-parseable context (application, endpoint, event, attempt number,
outcome) sufficient to reconstruct a delivery's history without a debugger.
User-facing failures (a failed delivery, a rejected request) MUST surface a
specific, actionable reason — not a generic error — both in logs and in the
API/UI. Background job failures MUST be visible (Sidekiq's own retry/dead-set
UI or equivalent) rather than silently swallowed.
**Rationale**: the product's core promise is letting an engineer understand
and fix a failed delivery quickly; that is impossible without disciplined,
structured observability from day one.

### IX. Test-First Reliability
Every feature MUST ship with automated tests proportionate to its risk: a
backend change gets a request spec (and model/service specs for logic outside
controllers); a frontend component or hook with logic gets a Vitest + React
Testing Library test; a critical user flow (e.g. register endpoint → publish
event → inspect delivery → replay) gets a Playwright end-to-end test. A pull
request that adds behavior with no corresponding test MUST NOT be merged.
Security-sensitive changes (Principles V and VI) additionally require a test
that proves the negative case (cross-tenant access denied, SSRF target
rejected, invalid signature rejected).
**Rationale**: tests are the only artifact that keeps a monolith's guarantees
(tenant isolation, delivery reliability, SSRF safety) true as the system grows
under multiple contributors and AI-assisted changes.

### X. Simplicity & Incremental, Spec-Driven Delivery
Favor the straightforward, boring solution over a clever or speculative
abstraction. Do not introduce a base class, generic helper, config layer, or
new dependency until at least two concrete call sites need it (YAGNI). Do not
build functionality that has not been scoped (e.g. authentication, billing,
notifications) ahead of a concrete spec asking for it. New features are
developed incrementally through the Spec Kit workflow (`/speckit-specify` →
`/speckit-plan` → `/speckit-tasks` → `/speckit-implement`), each increment
small enough to review as a coherent whole, extending an existing pattern in
preference to introducing a parallel one for the same concern.
**Rationale**: premature abstraction and premature scope are the most common
ways an AI-assisted codebase accumulates complexity nobody asked for.

## Technology & Operational Constraints

- **Stack is fixed**: Ruby on Rails (API-only) on Ruby 3.4+/Rails 8.x, PostgreSQL,
  Redis, Sidekiq on the backend; React 19 + TypeScript + Vite + Tailwind CSS v4
  + shadcn/ui on the frontend. Introducing a different language, framework, or
  datastore for a new feature requires an ADR (see Development Workflow) and
  explicit sign-off — it is never a default choice.
- **Dependencies**: prefer stable, actively maintained, open-source dependencies
  with no required paid subscription; avoid prerelease/beta/experimental
  versions; never add a dependency for something the standard library or an
  existing dependency already does. Lockfiles (`Gemfile.lock`,
  `pnpm-lock.yaml`) MUST be committed with every dependency change.
- **Database migrations**: every migration MUST be reversible (a working
  `down`/inverse) unless reversal is genuinely impossible, in which case the
  migration's PR description MUST say so and why. A migration that could lock
  or degrade a production-sized table (adding a NOT NULL column without a
  default, a non-concurrent index, a destructive column/table drop) MUST ship
  as a safe, multi-step migration (add → backfill → enforce) and never as a
  single blocking statement, once the application has production data.
- **Security scanning**: Brakeman and `bundler-audit` MUST pass (or have
  explicitly justified, documented exceptions) before backend work is
  considered done; `pnpm audit` likewise for the frontend. Secrets and `.env`
  files are never committed — only `.env.example` with placeholder values.
- **Preserve what already works**: the implemented frontend (its routes,
  component system, and the visual design system recorded in `DESIGN.md`) and
  the existing Docker Compose / local development environment (`compose.yaml`,
  `Makefile`, per-service Dockerfiles) are treated as a working baseline, not
  a draft. Changes to them require a concrete reason tied to a spec, not
  incidental reformatting or a parallel redesign.

## Development Workflow & Quality Gates

- Features are planned and built through Spec Kit: `/speckit-specify` to
  capture intent, `/speckit-plan` and `/speckit-tasks` to design and
  sequence the work, `/speckit-implement` to build it. A spec that implies a
  violation of a Core Principle above MUST be flagged and resolved (amend the
  spec, or request a constitution amendment) before planning proceeds.
- A change is reviewable only once its own quality gates pass: backend —
  RSpec, RuboCop (Rails Omakase), Brakeman, `bundler-audit`; frontend —
  `tsc --noEmit`, ESLint, Prettier check, Vitest, and (for flows touched by the
  change) Playwright. CI MUST run all of these; a red gate blocks merge.
- Significant architecture decisions — a new background job pattern, a new
  external integration, a change to delivery/retry semantics, a new datastore
  or service boundary — MUST be recorded as a short Architecture Decision
  Record (what was decided, why, and what alternative was rejected) alongside
  the change, not only as a code comment. Record it in the relevant README or
  a `docs/decisions/` entry; `AGENTS.md` remains the living summary of house
  style that this constitution governs.
- Code review verifies compliance with this constitution in addition to
  correctness; a reviewer who spots a violation (e.g. an unscoped tenant
  query, a controller with embedded business logic, an unsigned webhook
  delivery) blocks the change rather than deferring the fix to a follow-up.

## Governance

This constitution supersedes `AGENTS.md`, `README.md`, and any other practice
document where they conflict; those documents provide implementation detail
and day-to-day conventions within the boundaries this constitution sets, and
MUST be kept consistent with it rather than contradict it.

**Amendment procedure**: propose the change (what principle or section
changes, and why) in the same way any other spec-governing change is
proposed; a maintainer approves it explicitly before it is merged. On
approval, update this file, bump `CONSTITUTION_VERSION` per the policy below,
set `LAST_AMENDED_DATE` to the date of merge, and include a Sync Impact Report
HTML comment at the top of the diff summarizing what changed (removed before
the amendment is committed to history is not required, but reviewers should
see it in the PR).

**Versioning policy** (semantic versioning applied to governance):
- **MAJOR**: a principle is removed or redefined in a backward-incompatible
  way (e.g. relaxing the multi-tenant isolation or webhook-security
  guarantees).
- **MINOR**: a new principle or section is added, or existing guidance is
  materially expanded.
- **PATCH**: wording, clarification, typo, or non-semantic refinement.

**Compliance review**: every pull request's description MUST state, or make
evident from its diff and tests, how it satisfies the Core Principles above
most relevant to its change; a PR touching tenant-scoped data or outbound
webhook requests MUST explicitly confirm Principles V and VI are upheld.
Complexity that appears to violate Principle X (Simplicity) MUST be justified
in the PR description or removed.

**Version**: 1.0.0 | **Ratified**: 2026-11-30 | **Last Amended**: 2026-11-30
