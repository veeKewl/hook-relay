# Product

<!-- impeccable:product-schema 1 -->

## Platform

web

## Users

Software engineers and technical teams who need to publish events to, and
reliably deliver webhooks for, their own applications and customers. They use
HookRelay both proactively (monitoring delivery health) and reactively, often
under time pressure while debugging a production incident.

## Product Purpose

HookRelay is a webhook delivery and monitoring platform: it asynchronously
delivers published events to subscribed endpoints, retries failures, and
keeps a complete delivery history. Success means engineers can trust that
events reach their destinations, and when one doesn't, can understand why and
fix it quickly.

## Positioning

Competing webhook-delivery tools already deliver reliably. HookRelay's
differentiator is best-in-class debugging and troubleshooting UX — making
failure investigation and replay fast and precise (full request/response
detail, clear failure reasons, one-click replay) in a way that is the primary
design priority, not an afterthought bolted onto a delivery pipeline.

## Operating Context

Primary workflows:

1. Register an application that will publish events.
2. Manage that application's destination endpoints (subscriptions).
3. Publish events through the API.
4. Inspect delivery history for an application, endpoint, or event.
5. Investigate failed deliveries (request/response detail, error reason).
6. Replay a failed delivery.

HookRelay is a public portfolio project intended to demonstrate
senior-level engineering, architecture, testing, security, and deployment
practices.

## Capabilities and Constraints

- Architecture: REST (not GraphQL), a modular monolith (not microservices).
  PostgreSQL is the source of truth for persistent data; Redis + Sidekiq
  handle background job processing (webhook delivery, retries).
- TanStack Query is the single source of truth for server state on the
  frontend; Zustand is reserved for genuinely shared client-only state.
- Billing/subscriptions and Kubernetes are explicitly out of scope.
- Outbound webhook delivery must never fire real network requests during
  automated tests.
- Current implementation status: only the technical foundation exists
  (scaffolded frontend/backend, CI, a health-check endpoint). No domain
  models, authentication, or webhook delivery logic are implemented yet —
  see the root README for current status.
- Planned, not yet built: an interactive portfolio demo mode backed by
  mock/seeded data, so visitors can explore the dashboard, delivery
  history, and failure-investigation flows without a real backend or real
  webhook traffic. Data-fetching boundaries should allow the UI to run
  against either the real API or a mock data layer.

## Evidence on Hand

No real customer data, testimonials, case studies, or production delivery
volume exists yet. Future work must not fabricate any of these.

## Product Principles

1. Diagnosability over feature breadth — when a tradeoff arises, invest in
   failure detail and replay before new capability surface.
2. Reliability is non-negotiable — delivery guarantees and retry
   correctness outrank convenience features.
3. Engineer-grade clarity — present information the way a developer tool
   would: precise and data-dense, never marketing gloss (see Desired
   experience below).
4. Keep the system legible — a modular monolith, REST, and Postgres as the
   source of truth avoid distributed-systems complexity before it's earned.
5. Portfolio-grade craft — architecture, testing, and security decisions
   should be defensible and explainable, since this project exists to
   demonstrate senior engineering practice.

## Brand Commitments

Desired experience, confirmed and binding: professional, precise,
efficient, trustworthy, technical but approachable. This is a tool
engineers will use daily under time pressure — clarity and speed matter
more than visual flourish. It should feel akin to best-in-class developer
tools (e.g. Stripe's dashboard, GitHub, Linear) rather than a marketing
site. Register is product, not marketing: every screen should assume the
visitor is already a user trying to get something done, not a prospect
being sold to. No name, logo, or other visual identity is committed yet.

## Accessibility & Inclusion

- WCAG 2.1 AA as a baseline: sufficient color contrast, visible focus
  states, keyboard navigability, semantic HTML/ARIA for custom components.
- All interactive elements (including data tables and dialogs) must be
  operable via keyboard alone.
- Don't rely on color alone to convey delivery status — pair color with
  icons/text (e.g. "Failed" badge, not just a red dot).
