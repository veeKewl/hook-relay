# Specification Quality Checklist: Event Ingestion & Asynchronous Webhook Delivery

**Purpose**: Validate specification completeness and quality before proceeding to planning
**Created**: 2026-12-07
**Feature**: [spec.md](../spec.md)

## Content Quality

- [x] No implementation details (languages, frameworks, APIs)
- [x] Focused on user value and business needs
- [x] Written for non-technical stakeholders
- [x] All mandatory sections completed

## Requirement Completeness

- [x] No [NEEDS CLARIFICATION] markers remain
- [x] Requirements are testable and unambiguous
- [x] Success criteria are measurable
- [x] Success criteria are technology-agnostic (no implementation details)
- [x] All acceptance scenarios are defined
- [x] Edge cases are identified
- [x] Scope is clearly bounded
- [x] Dependencies and assumptions identified

## Feature Readiness

- [x] All functional requirements have clear acceptance criteria
- [x] User scenarios cover primary flows
- [x] Feature meets measurable outcomes defined in Success Criteria
- [x] No implementation details leak into specification

## Notes

- Two clarifications were resolved with the user (both option A) during
  drafting, recorded under **Clarifications**, mirroring the convention
  used in `specs/002-webhook-endpoints/spec.md`:
  1. Event-publishing auth: the source assumed an existing per-application
     API key; Phase 3/4 only built a workspace-wide token. Resolved by
     introducing a new, additive, application-scoped API key (an
     application may hold several), with its own user story (User Story 9)
     and requirements (FR-049–FR-054) for issuing, displaying once,
     listing, and revoking it, and wiring the existing mock API Keys page
     to it. The existing workspace token is untouched.
  2. Signing-secret storage: the source assumed Phase 4's signing secret
     could be reused for HMAC signing; Phase 4 stores only a one-way hash.
     Resolved by adding a new, encrypted-at-rest signing-secret column
     (FR-031), with pre-existing endpoints treated as needing rotation
     until their owner rotates them, visibly flagged in the Endpoints UI.
  Both are narrow, explicitly scoped, additive amendments to the prior
  phase's data model (FR-008 of `002-webhook-endpoints`), not a reopening
  of its already-shipped behavior.
- A related fork (how the local test receiver's destination gets past the
  existing HTTPS/private-address destination validator, FR-044) was
  resolved with a documented default (a narrow, development-only amendment
  to that validator) rather than a third clarification question, since only
  one reasonable approach exists for a destination check that otherwise
  categorically rejects the receiver's address.
- A second review pass (after initial drafting) caught and fixed: a
  contradiction between "no further automatic attempt" and "retry a stuck
  delivery" (resolved with a hard 2-attempt cap and a terminal "outcome
  unknown (interrupted)" failure state, FR-021); a missing live-update
  requirement behind SC-008 (added to FR-040 / User Story 7); an
  unreachable acceptance scenario (User Story 2's archived-application
  scenario rewritten as the race-condition Edge Case it actually describes);
  an inconsistent FR-015 claim about snapshotting signing configuration
  (corrected to destination URL only, since signing always uses the
  current secret per FR-026); an implementation detail ("PostgreSQL") in
  FR-011 and User Story 3 (replaced with "durably persisted"); and the
  `FR-020a` numbering hack (the whole functional-requirements list was
  renumbered sequentially, FR-001–FR-057).
- The user's illustrative example payload (`task.completed`) does not match
  the real, existing event-type catalog from Phase 4; the specification's
  own scenarios use real catalog values instead, called out in Assumptions.
- A third review pass caught and fixed: the development-only receiver
  allowance (FR-044/FR-045) only covered endpoint *registration*, which
  would have left every actual delivery to it blocked by the unchanged
  delivery-time SSRF check (US8 and acceptance criterion 7 require the full
  pipeline to work against it) — now explicitly named as an allow-listed
  host exception applying at both registration and delivery time, never a
  blanket private-range bypass; the source brief's entire "Automated
  testing" section had no corresponding requirement (added as FR-057);
  Constitution VII's (idempotency/reliability) and VIII's (observability)
  requirements were only in Assumptions, not testable Functional
  Requirements (added as FR-055, FR-056); FR-031 now explicitly states that
  both endpoint creation and secret rotation populate the new encrypted
  field, not only rotation; and two FR/scenario mentions of "Sidekiq" (an
  implementation detail) were reworded to "the background job system's own
  automatic re-execution."
- All items above pass.
