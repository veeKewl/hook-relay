# HookRelay

A developer-focused webhook delivery and monitoring platform. External applications
publish events through HookRelay's API; HookRelay delivers those events asynchronously
to subscribed endpoints, retries failed deliveries, keeps a full delivery history, and
gives engineers the tools to monitor and troubleshoot every webhook that goes out.

This is a public portfolio project built to demonstrate senior-level engineering
practices across architecture, testing, security, and deployment.

## Planned capabilities

The features below describe where the product is headed. **None of them are
implemented yet** — see [Project status](#project-status).

- Register applications and manage their webhook subscriptions
- Define and manage destination endpoints per application
- Publish events through a versioned REST API
- Asynchronously deliver events to subscribed endpoints with automatic retries
- Maintain a complete, queryable delivery history per event and endpoint
- Inspect and troubleshoot failed deliveries, including request/response detail
- Manually replay failed deliveries
- Dashboards for delivery health, latency, and failure rates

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
├── compose.yaml            Local development services (frontend, backend, sidekiq, postgres, redis)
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
```

- Frontend: http://localhost:5173
- Backend API: http://localhost:3000
- Health check: http://localhost:3000/api/v1/health

### Running services natively

```bash
# Frontend
cd frontend
pnpm install
pnpm dev

# Backend (requires local Postgres and Redis, or forward Dockerized ones)
cd backend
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
| `make migrate` | Run database migrations inside the backend container |

## Testing and linting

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

**Phase 0: project initialization.** This repository currently contains only the
technical foundation:

- A frontend shell with the full tooling stack configured and a minimal starter
  page, but no application UI or business logic.
- A backend shell with a single `GET /api/v1/health` endpoint and no domain
  models, authentication, or webhook delivery logic yet.
- Docker Compose, CI, and project documentation for ongoing development.

Visual design, the application's domain model, and all product features are
intentionally out of scope for this phase and will follow in subsequent work.
