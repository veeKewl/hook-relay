# HookRelay

A developer-focused webhook delivery and monitoring platform. External applications
publish events through HookRelay's API; HookRelay delivers those events asynchronously
to subscribed endpoints, retries failed deliveries, keeps a full delivery history, and
gives engineers the tools to monitor and troubleshoot every webhook that goes out.

This is a public portfolio project built to demonstrate senior-level engineering
practices across architecture, testing, security, and deployment.

## Planned capabilities

The features below describe where the product is headed. See
[Project status](#project-status) for what's actually implemented today.

- [x] Register applications and manage their lifecycle (view, edit, archive, restore)
- [x] Define and manage destination endpoints per application
- [x] Publish events through a versioned REST API
- [x] Asynchronously deliver events to subscribed endpoints (initial attempt + bounded crash recovery)
- [x] Maintain a complete, queryable delivery history per event and endpoint
- [x] Inspect delivery attempts, including HTTP response status and failure reason
- [x] Configurable automatic retry policies and manual/bulk replay
- [x] Dashboards for delivery health, latency, and failure rates

## Technology stack

| Layer | Choices |
| --- | --- |
| Frontend | React 19, TypeScript (strict), Vite, Tailwind CSS v4, shadcn/ui, Lucide React |
| Frontend data/state | TanStack Query, TanStack Table, React Hook Form + Zod, Zustand, React Router |
| Frontend tooling | pnpm, ESLint, Prettier, Vitest, React Testing Library, Playwright |
| Backend | Ruby 3.4, Rails 8.1 (API-only), PostgreSQL, Redis, Sidekiq |
| Backend tooling | RSpec, FactoryBot, WebMock, RuboCop (Rails Omakase), Brakeman, bundler-audit |
| Infrastructure | Docker, Docker Compose, GitHub Actions |

Architecture notes: REST (not GraphQL), a modular monolith (not microservices),
PostgreSQL as the system of record, Redis + Sidekiq for background job processing,
and TanStack Query as the single source of truth for server state on the frontend.

## Repository structure

```
hook-relay/
├── frontend/              React + TypeScript single-page app (Vite)
├── backend/                Rails API-only application
├── dev-webhook-receiver/    Standalone local test receiver for webhook delivery (dev-only, opt-in)
├── compose.yaml            Local development services (frontend, backend, sidekiq, postgres, redis, dev-webhook-receiver)
├── Makefile                 Convenience commands for local development
├── .github/workflows/      CI pipeline definitions
├── AGENTS.md                Engineering guidelines for AI-assisted development
└── PRODUCT.md                Product context for the design phase
```

## Local development setup

### Prerequisites

- Node.js 24 and [pnpm](https://pnpm.io) (`corepack enable` is enough to get pnpm)
- Ruby 3.4 (see `backend/.ruby-version`; [rbenv](https://github.com/rbenv/rbenv) or
  [rvm](https://rvm.io) recommended)
- Docker and Docker Compose
- PostgreSQL and Redis — not required locally if you use Docker Compose

### Quick start (Docker)

```bash
cp .env.example .env
make setup
make dev
make migrate
docker compose exec backend bin/rails db:seed  # creates a workspace, prints its API token
```

Copy the printed token into `frontend/.env` (`cp frontend/.env.example frontend/.env` first) as
`VITE_WORKSPACE_TOKEN`, then restart the frontend container so it picks it up.

- Frontend: http://localhost:5173
- Backend API: http://localhost:3001
- Health check: http://localhost:3001/api/v1/health

#### Local webhook delivery test receiver (optional)

To exercise the complete publish → match → sign → deliver → verify pipeline
against a real (local-only) destination, start the standalone test receiver
alongside the rest of the stack:

```bash
docker compose --profile dev up -d dev-webhook-receiver
```

It is never started by a plain `docker compose up`. See
[`dev-webhook-receiver/README.md`](dev-webhook-receiver/README.md) for how to
point an endpoint at it and verify a real signed delivery. Registering an
endpoint at its address only succeeds when the backend runs with
`RAILS_ENV=development` and `DEV_WEBHOOK_RECEIVER_HOSTS` (see `.env.example`)
names it explicitly — this allowance has no effect anywhere else.

### Running services natively

```bash
# Frontend
cd frontend
pnpm install
pnpm dev

# Backend (requires local Postgres and Redis, or forward Dockerized ones)
cd backend
bundle config set --local path .bundle/gems
bundle install
bin/rails db:prepare
bin/rails server
```

## Available commands

| Command | Description |
| --- | --- |
| `make setup` | Install dependencies and build Docker images |
| `make dev` | Start all services via Docker Compose |
| `make stop` | Stop all services |
| `make logs` | Tail logs for all services |
| `make test` | Run frontend and backend test suites |
| `make lint` | Run frontend and backend linters/static analysis |
| `make lint-frontend` | Run ESLint and check Prettier formatting |
| `make lint-backend` | Run RuboCop and Brakeman |
| `make rubocop` | Run RuboCop with the Rails Omakase rules |
| `make migrate` | Run database migrations inside the backend container |

## Testing and linting

`make setup` installs the host backend bundle, including RuboCop, into
`backend/.bundle/gems`. For native setup, use the Bundler commands above.

ESLint requires named declarations for standalone functions and named
callbacks for multi-statement frontend app logic. Use `for...of` for
iteration with side effects. Both linters enforce a 120-character code limit
with exceptions for constructs such as frontend strings and Ruby heredocs.
Prettier wraps frontend code at around 90 characters, and RuboCop enforces
`.each` over Ruby's `for` loops.

**Frontend** (from `frontend/`):

```bash
pnpm typecheck   # TypeScript
pnpm lint        # ESLint
pnpm format:check # Prettier
pnpm test        # Vitest + React Testing Library
pnpm test:e2e    # Playwright
pnpm build       # Production build
```

**Backend** (from `backend/`):

```bash
bundle exec rspec       # RSpec
bundle exec rubocop     # RuboCop (Rails Omakase)
bundle exec brakeman    # Security static analysis
bundle exec bundle-audit check  # Dependency vulnerability scan
```

## Project status

**Application Management is implemented**, specified and built via
[GitHub Spec Kit](specs/001-application-management/) (spec → plan → tasks →
implementation): registering, listing/searching/filtering (with infinite
scroll), viewing, editing, and archiving/restoring applications, against the
real Rails API and PostgreSQL, scoped per workspace. See
[`specs/001-application-management/spec.md`](specs/001-application-management/spec.md)
for the full behavior spec.

**Webhook Endpoints & Event Subscriptions is implemented**, specified and
built via [GitHub Spec Kit](specs/002-webhook-endpoints/) on top of
Application Management: registering, listing/searching/filtering, viewing,
editing, enabling/disabling, and archiving webhook endpoints per
application; managing their event-type subscriptions; generating,
revealing-once, and rotating each endpoint's signing secret (bcrypt-hashed
at rest); and narrowing which event types an application supports. See
[`specs/002-webhook-endpoints/spec.md`](specs/002-webhook-endpoints/spec.md)
for the full behavior spec. No real outbound HTTP request is made anywhere
in this feature — destination URLs are validated for shape and safety at
registration time only, with full re-validation at actual delivery time
(including DNS re-resolution) explicitly deferred to the delivery feature
that consumes these endpoints next.

**Event Ingestion & Asynchronous Webhook Delivery is implemented**,
specified and built via
[GitHub Spec Kit](specs/003-event-ingestion-delivery/) on top of the above:
publishing events through a versioned, application-API-key-authenticated
endpoint with idempotency; synchronous subscription matching and durable
delivery-record creation; asynchronous, SSRF-safe, HMAC-SHA256-signed
outbound delivery via Sidekiq, with a bounded (at most 2-attempt) crash-
recovery path and no unbounded automatic retrying; full delivery-attempt
history; and issuing/revoking per-application API keys. See
[`specs/003-event-ingestion-delivery/spec.md`](specs/003-event-ingestion-delivery/spec.md)
for the full behavior spec. The Events, Deliveries, and API Keys pages read
and write through this real backend.

**Reliable delivery (Phase 6)** adds application and endpoint retry policies,
durable automatic retries with backoff, manual and bulk replay, attempt history,
and live Failed Deliveries and Overview reporting. The new dashboard views use
v3 delivery reads. V1 event and v2 history contracts preserve the original
delivery cycle, including its terminal outcome after a later manual replay.
Replay audit entries identify the authorized workspace because the current
authentication scheme has no individual user identity.

**Authentication is not yet implemented.** Application Management endpoints
are gated by an interim, workspace-scoped token (`X-Workspace-Token`) rather
than real user accounts/login — see
[`specs/001-application-management/research.md`](specs/001-application-management/research.md#2-interim-authenticationworkspace-resolution-shim)
for why, and do not deploy this API publicly until a real auth feature
replaces it. For local use, `bin/rails db:seed` creates a workspace and
prints its token; put it in `frontend/.env` as `VITE_WORKSPACE_TOKEN`. Event
publishing (`POST /api/v1/events`) uses a separate, application-scoped API
key instead (`Authorization: Bearer hr_live_...`) — create one from the API
Keys page or `POST /api/v1/applications/:id/api_keys`.

### Phase 5 delivery cutover

The delivery table is the durable queue handoff. Publication commits the event
and matching deliveries in one transaction. A Sidekiq sweep submits committed
deliveries to Redis, and a separate PostgreSQL-only pass closes expired attempts
even when an enqueue is blocked.

An attempt must commit its send authorization before entering the HTTP client.
HookRelay can recover an interrupted attempt only after fencing it before
authorization or confirming its transport has closed. A database session loss
or an expired lease cannot prove an HTTP sender stopped. After the deadline,
an unresolved delivery is marked **Failed — outcome unknown** with no
replacement send. Receivers should deduplicate by logical delivery ID.
This also avoids holding a PostgreSQL lock during network I/O.

Deploy the v2 delivery-history readers and move the dashboard and known
consumers before retiring the legacy v1 delivery reads. For the private migration
window only, set LEGACY_DELIVERY_HISTORY=true on both the API and worker.
At cutover leave it disabled on both services. V1 delivery history returns
410, while v2 keeps historical outcome metadata and shows only destination
origins. Raw receiver content is no longer captured. Event publishing and
authorized event inspection remain under v1.

When Docker Desktop starts an existing stack after a code update, apply any pending
migrations from the repository root. The worker refuses to start delivery work
until the schema is ready.

```bash
docker compose stop sidekiq
docker compose exec backend bin/rails db:migrate
docker compose start sidekiq
docker compose exec backend curl -fsS http://localhost:3001/api/v1/health
```

Drain and stop the old Sidekiq workers before running the send-ownership
migration. Unfinished legacy attempts are conservatively marked as potentially
authorized. Reversing that data migration would erase the only record of
uncertain send ownership, so it is irreversible. Keep v1 raw history disabled
after retirement.

See [Phase 5 validation](specs/004-verify-webhook-delivery/quickstart.md) for
the automated gates and separate local and external smoke tests.

### Phase 6 delivery and replay decision

PostgreSQL remains the durable dispatch authority. Finalizing an attempt and
booking its next retry commit together. Redis is the handoff to Sidekiq, so
outages, a missed queue submission, or a duplicate job cannot erase scheduled
work or grant another send. Each work generation has one current send owner.
A replay requires a fresh confirmation when eligible, preserves the original
delivery ID, and uses one send attempt. Receiver-side deduplication remains
necessary. An unresolved prior send blocks replay until HookRelay verifies
closure. The verified closure can restore eligibility without rewriting the
original result or starting an automatic resend.

Before applying the Phase 6 migrations to an existing deployment, pause
publication and drain or stop Phase 5 workers. Keep raw v1 delivery history
disabled. Restart with compatible API and worker builds once the migrations
are applied. Pre-cutover deliveries retain the original automatic lifecycle.
When Phase 6 rows or receipts exist, keep the expanded schema and history.
Use a compatible deployment that stops new admissions for rollback. Older
workers cannot safely process the new states.

See the [Phase 6 specification](specs/005-reliable-delivery/spec.md) and
[validation quickstart](specs/005-reliable-delivery/quickstart.md) for the
operational checks.
