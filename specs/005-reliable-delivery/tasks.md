---
description: "Dependency-ordered implementation tasks for Phase 6 reliable delivery"
---

# Tasks: Phase 6 — Reliable Delivery, Automatic Retries, Manual Replay & Monitoring

**Input** — [Specification](spec.md), [implementation plan](plan.md), [research](research.md), [data model](data-model.md), [contracts](contracts/), and [validation quickstart](quickstart.md).

**Tests** — Required. Add the story's contract and behavior tests before its implementation. Verify the expected failure, then run the same tests against the completed story. Stub all outbound HTTP in automated runs. Reserve real local receiver traffic for the development quickstart.

**Organization** — All seven stories are P1. Story phases are ordered for readability. The dependency section determines when work and end-to-end verification can proceed.

## Format

`- [ ] Tnnn [P?] [USn?] Action with exact repository-relative path`

`[P]` marks a task that can run alongside another ready task with disjoint files. Story labels appear only in story phases. For new migrations the listed filenames follow the current schema sequence. If a timestamp is already taken when implementation starts, preserve migration order and allocate the next available version.

## Phase 1 — Setup

- [X] T001 Establish the Phase 3–5 test baseline using `.github/workflows/ci.yml` and `specs/004-verify-webhook-delivery/quickstart.md`. Confirm the isolated PostgreSQL/Redis setup, worker-free browser setup, and retired v1 delivery history. Record any pre-existing failures for comparison with T070.
- [X] T002 Extend shared test support for deterministic time, committed concurrent fixtures, and stubbed transport/queue faults using `backend/spec/support/committed_records.rb`, `backend/spec/support/stub_http_peer.rb`, and `backend/spec/rails_helper.rb`. Preserve the global WebMock network block.

## Phase 2 — Foundational

**Purpose** — Establish durable fields, ownership constraints, and compatibility before enabling any Phase 6 work.

- [X] T003 [P] Add model and constraint specs for policy shape, safe defaults, five-state storage, attempt ordering and ownership, legacy rows, same-application references, and one accepted replay per failure in `backend/spec/models/delivery_spec.rb`, `backend/spec/models/delivery_attempt_spec.rb`, and `backend/spec/models/delivery_replay_item_spec.rb`.
- [X] T004 [P] Pin backward-compatibility expectations for v1 event reads and both publish paths, v2 Pending/Processing filtering and full original-cycle arrays, stable terminal status and update time across manual replay, normalized safe errors, and retired v1 history in `backend/spec/requests/api/v1/events_spec.rb`, `backend/spec/requests/api/v1/event_ingestion_spec.rb`, `backend/spec/requests/api/v1/applications/events_spec.rb`, `backend/spec/requests/api/v1/deliveries_spec.rb`, and `backend/spec/requests/api/v2/deliveries_spec.rb`.
- [X] T005 Add the policy and delivery/attempt expansion in `backend/db/migrate/20261208000014_expand_reliable_delivery_state.rb`. Implement [policy constraints](data-model.md#application-and-endpoint-policies) for `Application.retries_enabled`, `Application.max_attempts`, `Application.initial_delay_seconds`, `Application.max_delay_seconds`, `WebhookEndpoint.retries_enabled`, `WebhookEndpoint.max_attempts`, `WebhookEndpoint.initial_delay_seconds`, `WebhookEndpoint.max_delay_seconds`, `WebhookEndpoint.destination_revision`, and all four fields of `Delivery.policy_snapshot`. Add [logical delivery fields](data-model.md#logical-delivery) `Delivery.engine_version`, `Delivery.original_destination_revision`, `Delivery.first_terminal_failure_at`, `Delivery.status`, `Delivery.attempts_count`, `Delivery.current_attempt_id`, `Delivery.last_attempt_started_at`, `Delivery.work_kind`, `Delivery.work_generation`, `Delivery.work_due_at`, `Delivery.last_enqueued_at`, `Delivery.automatic_attempts_count`, `Delivery.interruption_recovery_used`, `Delivery.processing_expires_at`, `Delivery.recovery_eligible_at`, `Delivery.failure_generation`, `Delivery.last_terminal_failed_at`, `Delivery.last_failure_reason`, and `Delivery.unresolved_send_attempt_id`. Preserve and safely widen the [attempt fields](data-model.md#attempts-and-authoritative-closure) as needed, including `DeliveryAttempt.attempt_number`, `DeliveryAttempt.origin`, `DeliveryAttempt.interruption_recovery`, `DeliveryAttempt.error_category`, `DeliveryAttempt.observed_at`, and `DeliveryAttempt.scheduled_retry_at`.
- [X] T006 Add application-owned replay items and same-owner pointers in `backend/db/migrate/20261208000015_create_delivery_replay_items.rb`. Implement [replay identity and constraints](data-model.md#replay-item-and-confirmation) for `DeliveryReplayItem.id`, `DeliveryReplayItem.application_id`, `DeliveryReplayItem.workspace_id`, `DeliveryReplayItem.delivery_id`, `DeliveryReplayItem.confirmation_id`, `DeliveryReplayItem.confirmation_digest`, `DeliveryReplayItem.expected_failure_generation`, `DeliveryReplayItem.expected_endpoint_revision`, `DeliveryReplayItem.destination_change_acknowledged`, `DeliveryReplayItem.destination_url`, `DeliveryReplayItem.admission_status`, `DeliveryReplayItem.execution_status`, `DeliveryReplayItem.execution_failure_reason`, `DeliveryReplayItem.result_at`, `DeliveryReplayItem.accepted_at`, and `DeliveryReplayItem.refusal_reason`. Apply same-delivery constraints for `Delivery.current_replay_item_id` in the [delivery model](data-model.md#logical-delivery) and `DeliveryAttempt.replay_item_id` in the [attempt model](data-model.md#attempts-and-authoritative-closure).
- [X] T007 Stage bounded legacy backfill, concurrent indexes where needed, validation and safe rollback guards in `backend/db/migrate/20261208000016_backfill_reliable_delivery_history.rb`, `backend/db/migrate/20261208000017_index_reliable_delivery_work.rb`, `backend/db/migrate/20261208000018_validate_reliable_delivery_constraints.rb`, and `backend/db/structure.sql`. Preserve [logical delivery identity and tenant relations](data-model.md#logical-delivery) for `Delivery.id`, `Delivery.application_id`, `Delivery.event_id`, `Delivery.webhook_endpoint_id`, `Delivery.destination_url`, and `Delivery.created_at`. Backfill legacy mode and `Delivery.first_terminal_failure_at` from terminal failure evidence per the [logical delivery model](data-model.md#logical-delivery), without scheduling past failures. Preserve legacy authorization evidence. Apply [rollout rules](data-model.md#indexes-and-rollout).
- [X] T008 Wire persistence associations, scopes, and validations in `backend/app/models/delivery.rb`, `backend/app/models/delivery_attempt.rb`, `backend/app/models/delivery_replay_item.rb`, `backend/spec/factories/deliveries.rb`, `backend/spec/factories/delivery_attempts.rb`, and `backend/spec/factories/delivery_replay_items.rb`. Enforce the [attempt ownership and measurement rules](data-model.md#attempts-and-authoritative-closure) for `DeliveryAttempt.id`, `DeliveryAttempt.delivery_id`, `DeliveryAttempt.destination_url`, `DeliveryAttempt.outcome`, `DeliveryAttempt.started_at`, `DeliveryAttempt.request_started_at`, `DeliveryAttempt.completed_at`, `DeliveryAttempt.http_status`, `DeliveryAttempt.duration_ms`, `DeliveryAttempt.send_authorized_at`, and `DeliveryAttempt.transport_closed_at`. Add legacy, scheduled and replay traits for committed fixtures.
- [X] T009 Implement one legacy status/error projection and matching v2 list filters in `backend/app/lib/delivery_history.rb`, `backend/app/controllers/concerns/reads_delivery_history.rb`, `backend/app/controllers/concerns/publishes_events.rb`, `backend/app/controllers/api/v1/events_controller.rb`, and `backend/app/controllers/api/v2/deliveries_controller.rb`. Project Scheduled as Processing and use `Delivery.first_terminal_failure_at` per the [logical delivery model](data-model.md#logical-delivery) to keep the original cycle terminal and stable. Keep the v2 attempt array limited to that cycle. Add effective lifecycle, due time, and safe latest failure to authorized v1 event reads only. Preserve existing v1/v2 field and publish semantics and deny retired raw history per the [operations contract](contracts/delivery-operations.md#compatibility-and-receiver-behavior).
- [X] T010 [P] Add v3 routing support to `frontend/src/lib/api/http-client.ts` and its version routing tests in `frontend/src/lib/api/http-client.test.ts`. Check `frontend/vite.config.ts` against existing same-origin paths and configured API base URLs. Preserve v1 and v2 routing and structured errors.

**Checkpoint** — Legacy reads, writes and jobs still work with the expanded schema. Storage can represent new scheduled/replay work while retaining historical evidence.

## Phase 3 — US1 Recover from temporary endpoint failures (P1, MVP)

**Goal** — Send eligible automatic retries at their persisted due times through the existing worker. Stop on success, permanent failure or exhaustion. Covers FR-001–005, FR-011 and FR-019.

**Independent test** — Stub 503 → 503 → 200, 429 with Retry-After, permanent 400, and repeated 500. Assert due times with controlled jitter, exact attempt counts, and terminal states. Test disabled retries and failed queue handoff.

### Tests

- [X] T011 [P] [US1] Add deterministic classification and scheduling cases in `backend/spec/services/deliveries/retry_decision_spec.rb`. Cover 408/429/5xx, 2xx, other 4xx/redirects, temporary and permanent transport failures, jitter bounds, cap, valid delta/date Retry-After, and malformed, duplicate or past values.
- [X] T012 [P] [US1] Extend sender tests in `backend/spec/services/deliveries/safe_request_client_spec.rb` for typed DNS/connection outcomes, response observation time and bounded Retry-After, maintained deadlines, blocked destinations and redirects, and omission of raw receiver content.
- [X] T013 [P] [US1] Add publisher and worker integration coverage in `backend/spec/services/events/publisher_spec.rb`, `backend/spec/services/deliveries/dispatcher_spec.rb`, and `backend/spec/jobs/delivery_job_spec.rb`. Assert stable IDs and signatures, policy snapshots, no send before due time, atomic attempt/schedule, success, exhaustion, disabled policy, and rediscovery after failed enqueue.

### Implementation

- [X] T014 [US1] Implement default and effective policy lookup in `backend/app/models/application.rb`, `backend/app/models/webhook_endpoint.rb`, and `backend/app/services/deliveries/retry_policy.rb`. Update the existing fan-out in `backend/app/services/events/publisher.rb` to persist immutable `Delivery.policy_snapshot.enabled`, `Delivery.policy_snapshot.max_attempts`, `Delivery.policy_snapshot.initial_delay_seconds`, and `Delivery.policy_snapshot.max_delay_seconds` per the [policy model](data-model.md#application-and-endpoint-policies), with initial dispatch intent, original URL, and `Delivery.original_destination_revision` from the [delivery model](data-model.md#logical-delivery) in the same transaction.
- [X] T015 [P] [US1] Implement bounded retry classification and deterministic clock/random seams in `backend/app/services/deliveries/retry_decision.rb` using FR-001–004. Return a terminal reason or a jittered due time for the finalizer to commit under the delivery lock.
- [X] T016 [P] [US1] Extend `backend/app/services/deliveries/safe_request_client.rb` to surface typed failure and safe bounded Retry-After metadata without bypassing `backend/app/lib/destination_safety.rb`. Preserve timeouts, TLS, protected address selection, no redirects, and the no-raw-content cutover.
- [X] T017 [US1] Implement regular due-work claim, attempt creation, and atomic finalization in `backend/app/models/delivery.rb` and `backend/app/services/deliveries/attempt_finalizer.rb`. Use the [delivery transition rules](data-model.md#lifecycle-and-transaction-boundaries) for `Delivery.work_generation`, `Delivery.work_due_at`, `Delivery.automatic_attempts_count`, `DeliveryAttempt.scheduled_retry_at`, and terminal failure fields including `Delivery.first_terminal_failure_at` per the [logical delivery model](data-model.md#logical-delivery). Fence the current attempt, prevent premature retries, and expire uncertain work without granting a replacement before US7.
- [X] T018 [US1] Integrate retry dispatch, address and signing checks, preserved outbound metadata, and safe diagnostics in `backend/app/services/deliveries/dispatcher.rb` and `backend/app/services/deliveries/signer.rb`. Recheck app and endpoint activity, original URL and `Delivery.original_destination_revision` per the [delivery model](data-model.md#logical-delivery) at the final send gate. Reject an edited and restored URL. Serialize current secret read/signing with rotation, then release database locks before network I/O.
- [X] T019 [US1] Extend due-work reservation and generation-aware jobs in `backend/app/services/deliveries/sweeper.rb` and `backend/app/jobs/delivery_job.rb`. Bound the scan, recover expired enqueue reservations, submit outside the transaction, and limit old job arguments to compatible legacy work. Keep Sidekiq from issuing uncontrolled extra attempts.

## Phase 4 — US2 Manage retry policies (P1)

**Goal** — Manage application defaults and endpoint inheritance/overrides without changing existing schedules. Covers FR-002–003, FR-018.

**Independent test** — Save and remove an override, edit the app default, and compare newly published snapshots with policy and due time for existing work. Deny an invalid edit and a foreign/publish-key request.

### Tests

- [X] T020 [P] [US2] Pin both v1 policy resources, read and replacement bodies, inheritance, bounds, unchanged values after invalid updates, and authorization failures in `backend/spec/requests/api/v1/retry_policies_spec.rb`.
- [X] T021 [P] [US2] Test effective source, reset to inheritance, validation and feedback for policy forms in `frontend/src/features/applications/retry-policy-editor.test.tsx` and `frontend/src/features/applications/retry-policy-schemas.test.ts`.

### Implementation

- [X] T022 [US2] Implement validated policy replacement in `backend/app/services/deliveries/retry_policy.rb`, `backend/app/models/application.rb`, and `backend/app/models/webhook_endpoint.rb`. Enforce the [four policy field constraints](data-model.md#application-and-endpoint-policies) with consistent model, payload and database semantics. Preserve disabled and cap-one behavior.
- [X] T023 [US2] Add scoped v1 GET/PUT routes and response serialization in `backend/config/routes.rb` and the shared `backend/app/controllers/api/v1/retry_policies_controller.rb` using the [policy contract](contracts/retry-policies.md).
- [X] T024 [P] [US2] Add typed policy requests and Zod form/response validation in `frontend/src/lib/api/retry-policies.ts` and `frontend/src/features/applications/retry-policy-schemas.ts`. Connect policy queries and update invalidation in the shared `frontend/src/features/applications/retry-policy-editor.tsx`.
- [X] T025 [US2] Add application default editing and endpoint effective policy/inheritance controls in `frontend/src/features/applications/retry-policy-editor.tsx`, `frontend/src/features/applications/application-detail-sheet.tsx`, and `frontend/src/features/endpoints/endpoint-detail-sheet.tsx`. Explain that policy changes affect future deliveries.

## Phase 5 — US3 Replay a failed delivery (P1)

**Goal** — Admit a confirmed manual replay once, preserve the payload and delivery identity, and record who requested it and how it ended. Covers FR-005–008, FR-010–011 and FR-018–020.

**Independent test** — Confirm a replay of an eligible stored failure. Resubmit and race the confirmations. Verify one receiver attempt with original IDs/data, current signing, safe audit details, no follow-on retry, and rejection of stale destination or ownership.

### Tests

- [X] T026 [P] [US3] Pin preview and single-confirmation contract, same-confirmation repeat, foreign workspace rejection, changed target acknowledgment, stale failure, active retry and blocked ownership in `backend/spec/requests/api/v3/delivery_replays_spec.rb`.
- [X] T027 [P] [US3] Test admission and runtime using committed races and transport stubs in `backend/spec/services/deliveries/replay_admission_spec.rb` and `backend/spec/services/deliveries/replay_dispatch_spec.rb`. Include monotonic destination revision, same-origin edits, rotation, no overlapping work, no automatic follow-on, cancellation, and app/endpoint states.
- [X] T028 [P] [US3] Test confirmation, changed-target acknowledgment, duplicate submit behavior and queued/result feedback in `frontend/src/features/deliveries/replay-dialog.test.tsx`.

### Implementation

- [X] T029 [US3] Implement preview and signed confirmation binding in `backend/app/services/deliveries/replay_confirmation.rb` and URL-only revision advancement in `backend/app/models/webhook_endpoint.rb`. Use the [policy model](data-model.md#application-and-endpoint-policies) for `WebhookEndpoint.destination_revision` and [replay model](data-model.md#replay-item-and-confirmation) for `DeliveryReplayItem.confirmation_id`, `DeliveryReplayItem.confirmation_digest`, `DeliveryReplayItem.expected_failure_generation`, `DeliveryReplayItem.expected_endpoint_revision`, and `DeliveryReplayItem.destination_change_acknowledged`. Bind claims without exposing the raw URL or storing the token.
- [X] T030 [US3] Implement fixed-selection registration, single-item admission, receipt and atomic quota consumption in `backend/app/services/deliveries/replay_admission.rb`, `backend/app/models/delivery_replay_item.rb`, and `backend/app/models/delivery.rb`. Apply the [replay acceptance model](data-model.md#replay-item-and-confirmation) for `DeliveryReplayItem.admission_status`, `DeliveryReplayItem.result_at`, `DeliveryReplayItem.accepted_at`, `DeliveryReplayItem.refusal_reason`, and `Delivery.current_replay_item_id`. Recheck current failure generation and ownership under lock before writing Pending work.
- [X] T031 [US3] Extend replay claim, final checks, and execution result recording in `backend/app/services/deliveries/dispatcher.rb`, `backend/app/services/deliveries/attempt_finalizer.rb`, and `backend/app/models/delivery.rb`. Follow the [replay execution rules](data-model.md#replay-item-and-confirmation) for `DeliveryReplayItem.destination_url`, `DeliveryReplayItem.execution_status`, and `DeliveryReplayItem.execution_failure_reason`, and the [attempt rules](data-model.md#attempts-and-authoritative-closure) for `DeliveryAttempt.origin` and `DeliveryAttempt.replay_item_id`. Use the approved revision and original event, persist cancellation without an invented attempt, and end after the one attempted replay.
- [X] T032 [US3] Wire workspace-authorized v3 preview and confirmation for one selected item in `backend/app/controllers/api/v3/delivery_replays_controller.rb` and `backend/config/routes.rb`. Use [replay response semantics](contracts/delivery-operations.md#replay-preview-and-confirmation) and allow the scoped confirmation proof only in the authorized preview response. Redact proof and target data in `backend/config/initializers/filter_parameter_logging.rb`.
- [X] T033 [P] [US3] Build a reusable confirmation dialog and validated replay client in `frontend/src/features/deliveries/replay-dialog.tsx`, `frontend/src/features/deliveries/replay-queries.ts`, and `frontend/src/lib/api/delivery-replays.ts`. Keep the confirmation stable across a request retry. Show safe event/endpoint information, deduplication guidance, queued feedback and actionable refusal.
- [X] T034 [US3] Implement the single replay action and mutation invalidation in `frontend/src/features/deliveries/replay-action.tsx` and `frontend/src/features/deliveries/replay-queries.ts`. Test against supplied authoritative eligibility and receipt fixtures in `frontend/src/features/deliveries/replay-dialog.test.tsx`. Delivery Detail attaches this action in T040.

## Phase 6 — US4 Inspect the complete attempt history (P1)

**Goal** — Inspect a consistent five-state delivery and a paginated, redacted attempt timeline, including replay receipts. Covers FR-005, FR-013–014, FR-018, FR-020–021.

**Independent test** — Load a stored scheduled, interrupted, replayed and historical delivery. Compare status, monotonic attempts, timing, origins and receipts across views, including a pre-claim cancellation that has no attempt.

### Tests

- [X] T035 [P] [US4] Pin summary/detail, attempt list and item and replay history routes in `backend/spec/requests/api/v3/deliveries_spec.rb`. Exercise pagination, cross-tenant IDs, missing measurements, origin/sequence, current versus historical booked time, raw field omission, and canceled history.
- [X] T036 [P] [US4] Add timeline and refresh tests for Scheduled, Pending replay, late eligibility and terminal updates in `frontend/src/features/deliveries/delivery-detail-sheet.test.tsx`, `frontend/src/features/events/event-detail-sheet.test.tsx`, and `frontend/e2e/event-delivery.spec.ts`. Exercise the publish → inspect → replay path with stubbed delivery progression.

### Implementation

- [X] T037 [US4] Project delivery summaries, safe diagnostics and replay eligibility in `backend/app/services/deliveries/history_query.rb` and `backend/app/controllers/api/v3/deliveries_controller.rb`. Apply [delivery time and failure rules](data-model.md#logical-delivery) for `Delivery.status`, `Delivery.last_terminal_failed_at`, `Delivery.last_failure_reason`, and `Delivery.work_due_at`. Include the latest accepted replay on detail, keep v3 lists summary-only, and validate scope-bound cursors.
- [X] T038 [US4] Serve authorized, redacted attempt list/detail and replay history subresources in `backend/app/controllers/api/v3/delivery_attempts_controller.rb`, `backend/app/controllers/api/v3/delivery_replay_history_controller.rb`, and `backend/config/routes.rb`. Apply [attempt compatibility and measurement rules](data-model.md#attempts-and-authoritative-closure) and expose origin, chronological order, nullable observations, historical scheduled time, and cancellation receipts.
- [X] T039 [P] [US4] Implement v3 Zod projections and paginated delivery, attempt and receipt queries in `frontend/src/features/deliveries/schemas.ts`, `frontend/src/features/deliveries/queries.ts`, and `frontend/src/lib/api/deliveries.ts`. Keep legacy and effective status schemas distinct. Refresh active/queued/scheduled detail and update failed-detail eligibility on focus.
- [X] T040 [US4] Render native delivery status and shared inspectable timeline in `frontend/src/features/deliveries/deliveries-page.tsx`, `frontend/src/features/deliveries/delivery-detail-sheet.tsx`, `frontend/src/features/deliveries/attempt-timeline.tsx`, and `frontend/src/features/deliveries/status-badges.tsx`. Display safe reasons, pending due time, measured fields, historical attempts and manual receipts. Attach the T034 replay action using authoritative eligibility.
- [X] T041 [US4] Use authorized effective lifecycle in Events in `frontend/src/features/events/event-detail-sheet.tsx`, `frontend/src/features/events/schemas.ts`, and `frontend/src/features/events/queries.ts`. Maintain compatibility with v1 read/publish payloads and add polling of unfinished delivery summaries with bounded foreground refresh.
- [X] T042 [US4] Run the focused history and event integration coverage in `backend/spec/requests/api/v3/deliveries_spec.rb` and `frontend/e2e/event-delivery.spec.ts`. Verify a replay admission refreshes the detail without a page reload and healthy foreground status changes meet SC-004.

## Phase 7 — US5 Triage failed deliveries and replay a batch (P1)

**Goal** — Search real failures by authorized filters, act on a fixed selection, and resume unfinished admissions after interruption. Covers FR-008–009, FR-014–015 and FR-017–018.

**Independent test** — Seed two workspaces and matching/nonmatching filters. Confirm a bounded mixed batch, interrupt after a partial commit, resubmit the identical confirmation and verify no duplicate accepted item or expanded selection.

### Tests

- [X] T043 [P] [US5] Pin failure filters, UTC range, exact ID search, tie-break paging, and replay-in-progress visibility in `backend/spec/requests/api/v3/failed_deliveries_spec.rb`. Add mixed bulk outcomes, 51-item rejection, unauthorized batch atomicity and replay resume after lost acknowledgment in `backend/spec/requests/api/v3/delivery_replays_spec.rb`. Use `backend/spec/services/deliveries/replay_admission_spec.rb` for concurrent resubmissions, stable refusals, rolling-window edges, and workspace-wide limits across applications.
- [X] T044 [P] [US5] Test persisted failure filters, selection confirmation, per-item results, and queue/interruption/failure feedback in `frontend/src/features/failed-deliveries/failed-deliveries-page.test.tsx` and `frontend/e2e/failed-deliveries.spec.ts`.

### Implementation

- [X] T045 [US5] Implement failed-list query and API route in `backend/app/services/deliveries/failed_deliveries_query.rb`, `backend/app/services/deliveries/report_filters.rb`, `backend/app/controllers/api/v3/failed_deliveries_controller.rb`, and `backend/config/routes.rb`. Follow the [failure-read contract](contracts/monitoring-and-receiver.md#failed-deliveries) and [model](data-model.md#logical-delivery) for `Delivery.last_terminal_failed_at`, `Delivery.last_failure_reason`, and `Delivery.current_replay_item_id`. Validate the date and workspace scope shared with US6 and keep complete attempt arrays out of the listing.
- [X] T046 [US5] Enable fixed bulk selection and resumable per-item admission in `backend/app/services/deliveries/replay_confirmation.rb`, `backend/app/services/deliveries/replay_admission.rb`, and `backend/app/controllers/api/v3/delivery_replays_controller.rb`. Implement [replay-item durability](data-model.md#replay-item-and-confirmation) and FR-009. Authorize the complete selection before progressing, return recorded results unchanged, evaluate only unfinished items, and spend each allowance once in the item transaction.
- [X] T047 [P] [US5] Add validated failed-delivery requests and filtered query keys in `frontend/src/lib/api/failed-deliveries.ts` and `frontend/src/features/failed-deliveries/queries.ts`. Respect cursor and replay-state transitions and invalidate on receipt or completion.
- [X] T048 [US5] Connect the Failed Deliveries page to real reads and shared detail in `frontend/src/features/failed-deliveries/failed-deliveries-page.tsx` and `frontend/src/features/deliveries/replay-dialog.tsx`. Implement filter and keyboard-accessible fixed-selection confirmation, changed-target acknowledgment, retry of the same interrupted confirmation, links, per-item feedback and queued/completed states. Remove obsolete mock detail/timeline in `frontend/src/features/failed-deliveries/mock-delivery-detail-sheet.tsx` and `frontend/src/features/failed-deliveries/mock-attempt-timeline.tsx` after replacing their call sites.
- [X] T049 [US5] Run the bulk and failure integration cases in `backend/spec/requests/api/v3/delivery_replays_spec.rb` and `frontend/e2e/failed-deliveries.spec.ts`. Verify replay success removes the filtered row while detail retains the original failure and replay receipt.

## Phase 8 — US6 Monitor real delivery activity (P1)

**Goal** — Replace Overview's simulated cards, charts and endpoint summaries with authorized persisted cohorts and measurements. Covers FR-016–018 and SC-005.

**Independent test** — Seed a known UTC cohort including one replay, one scheduled retry, missing measurements and another workspace. Compare totals, daily buckets, endpoint summaries and weighted attempt averages with expected values.

### Tests

- [X] T050 [P] [US6] Pin both monitoring routes and scope validation in `backend/spec/requests/api/v3/delivery_metrics_spec.rb`. Verify date boundaries, empty denominators and days, scheduled-only pending retries, one row per logical delivery, average/sample counts, scoped endpoint summaries and bounded recent events.
- [X] T051 [P] [US6] Test real Overview query states, chart changes, filters and event navigation in `frontend/src/features/overview/overview-page.test.tsx` and `frontend/e2e/overview.spec.ts`. Verify the existing publish interaction uses real event publication and stubs all outbound progression during browser tests.

### Implementation

- [X] T052 [US6] Implement scoped PostgreSQL cohort, UTC daily buckets, separate measured-attempt totals, and endpoint/recent event projections in `backend/app/services/deliveries/metrics_query.rb` using `backend/app/services/deliveries/report_filters.rb`. Use [logical delivery cohort fields](data-model.md#logical-delivery) `Delivery.application_id`, `Delivery.webhook_endpoint_id`, `Delivery.created_at`, and `Delivery.status`, and [attempt measurement fields](data-model.md#attempts-and-authoritative-closure) `DeliveryAttempt.delivery_id`, `DeliveryAttempt.completed_at`, `DeliveryAttempt.http_status`, and `DeliveryAttempt.duration_ms`. Aggregate from a consistent snapshot and keep each logical delivery separate from attempt sample counts.
- [X] T053 [US6] Expose the [monitoring contract](contracts/monitoring-and-receiver.md#overview) in `backend/app/controllers/api/v3/delivery_metrics_controller.rb` and `backend/config/routes.rb`. Reuse authorized report filters, enforce bounded requests, scope the endpoint cursor, and omit payloads.
- [X] T054 [P] [US6] Add Zod metric envelopes and scoped chart/summary queries in `frontend/src/lib/api/delivery-metrics.ts`, `frontend/src/features/overview/schemas.ts`, and `frontend/src/features/overview/queries.ts`. Preserve nullable measures and controlled labels for absent samples.
- [X] T055 [US6] Replace Overview mocks with authorized reads, existing Recharts, and the real publish dialog in `frontend/src/features/overview/overview-page.tsx`, `frontend/src/features/overview/stat-row.tsx`, `frontend/src/features/overview/delivery-volume-chart.tsx`, and `frontend/src/features/overview/endpoint-health-list.tsx`. Replace mock event widgets in `frontend/src/features/overview/mock-events-table.tsx` and `frontend/src/features/overview/mock-publish-event-dialog.tsx` after removing call sites. Update obsolete overview simulation expectations in `frontend/e2e/overview.spec.ts` and use server aggregates in place of mock calculations in `frontend/src/features/overview/stats.ts` and `frontend/src/features/overview/stats.test.ts`.

## Phase 9 — US7 Recover safely from queue and worker interruptions (P1)

**Goal** — Protect send ownership and recover committed work through partial failures. Verified late closure restores only manual eligibility. Covers FR-010–012, FR-019–021 and SC-006–007.

**Independent test** — Race claims and pause a worker at its final send check. Interrupt Redis and expire the authorized attempt without closure. Verify no replacement send until trusted closure followed by a new confirmed manual replay. Recover safe stale automatic work inside its configured limits.

### Tests

- [X] T056 [P] [US7] Add committed-connection race tests for duplicate generations, pause before/after send authorization, stale or incorrect proof, safe retirement, results just before and at expiry for each attempt kind, URL edit and reversion, and a late verified closure in `backend/spec/models/delivery_spec.rb` and `backend/spec/services/deliveries/dispatcher_spec.rb`. Assert immutable terminal history and zero overlap.
- [X] T057 [P] [US7] Add independent recovery and handoff tests in `backend/spec/services/deliveries/sweeper_spec.rb` and `backend/spec/jobs/delivery_job_spec.rb`. Cover lost/ambiguous enqueue, restart, concurrent reservations, blocked Redis during expiry, single interruption recovery within budget, unchanged due times, and Phase 5 job compatibility. Verify ten due intents committed while handoff is unavailable and a retry booked from an in-flight failure during the outage. Confirm recovery and the two-minute target separately from already-scheduled work.
- [X] T058 [P] [US7] Extend the replay authorization tests in `backend/spec/requests/api/v3/delivery_replays_spec.rb` to deny unresolved interrupted replays, reject unverified late outcomes and allow a fresh manual confirmation after verified closure without creating automatic work. Cover legacy ambiguity and an unchanged original attempt.

### Implementation

- [X] T059 [US7] Implement deadline-aware reconciliation and safe single interruption recovery in `backend/app/services/deliveries/recovery.rb`, `backend/app/models/delivery.rb`, and `backend/app/services/deliveries/attempt_finalizer.rb`. Implement [delivery lifecycle ownership](data-model.md#lifecycle-and-transaction-boundaries) and [durable fields](data-model.md#logical-delivery) for `Delivery.processing_expires_at`, `Delivery.recovery_eligible_at`, `Delivery.unresolved_send_attempt_id`, `Delivery.interruption_recovery_used`, and `Delivery.automatic_attempts_count`. Mark `DeliveryAttempt.interruption_recovery` and its automatic origin under the [attempt rules](data-model.md#attempts-and-authoritative-closure). Apply the explicit deadlines by attempt kind in the [lifecycle table](data-model.md#lifecycle-and-transaction-boundaries). Fence late finalization even when periodic expiry is delayed. Preserve Phase 5 rules for pre-cutover in-flight work.
- [X] T060 [US7] Implement the trusted proof-only close path in `backend/app/services/deliveries/dispatcher.rb`, `backend/app/services/deliveries/safe_request_client.rb`, and `backend/app/services/deliveries/recovery.rb`. Apply [closure invariants](data-model.md#attempts-and-authoritative-closure) for `DeliveryAttempt.send_authorized_at`, `DeliveryAttempt.transport_closed_at`, and `Delivery.unresolved_send_attempt_id`. Persist authoritative known outcome and closure together when available. After expiry, clear unresolved ownership only for the verified attempt and leave result, counts, failure generation and schedule unchanged.
- [X] T061 [US7] Integrate database-only reconciliation into `backend/app/services/deliveries/sweeper.rb` and `backend/config/initializers/sidekiq.rb`. Guarantee independent expiry under queue failure, use bounded reservations/index support, surface structured dispatch and worker failures, and retry Redis submission without creating another work generation.
- [X] T062 [US7] Run the end-to-end recovery and authorization specs in `backend/spec/services/deliveries/sweeper_spec.rb`, `backend/spec/services/deliveries/dispatcher_spec.rb`, and `backend/spec/requests/api/v3/delivery_replays_spec.rb`. Verify legacy processing, durable recovery across restarts and safe late manual eligibility.

## Phase 10 — Polish and cross-cutting release validation

**Purpose** — Satisfy FR-022 and verify all measurable outcomes before release.

- [X] T063 [P] Add receiver scenario, timing, reset, signature-verification and bounded capture tests in `backend/spec/services/deliveries/dev_receiver_scenario_spec.rb`, with no real network. Extend `dev-webhook-receiver/receiver.rb` and `dev-webhook-receiver/README.md` to implement and document the [opt-in local receiver contract](contracts/monitoring-and-receiver.md#local-development-receiver), preserving its existing development isolation.
- [X] T064 [P] Add the development-only terminal monitoring fixture task in `backend/lib/tasks/phase6_monitoring_fixture.rake` and confirm both the ordinary and deep replay-history fixture shapes and zero dispatch in `backend/spec/tasks/phase6_monitoring_fixture_spec.rb`. Follow SC-005 and the fixture command in `specs/005-reliable-delivery/quickstart.md`.
- [X] T065 [P] Record the delivery/retry decision, migration/cutover and rollback procedures, and implemented project status in `README.md`. Update receiver deduplication and replay guarantees in `frontend/src/features/documentation/documentation-page.tsx`. Document workspace-level attribution and preserve earlier phase contracts.
- [X] T066 [P] Add a focused redaction regression covering failure diagnostics, replay confirmation, and blocked sends in `backend/spec/services/deliveries/phase6_redaction_spec.rb`. Verify structured operational records and the absence of managed credentials, sensitive URLs, signatures, publisher data and raw receiver content across logs and new history.
- [X] T067 Rehearse migration and compatible rollback behavior against a disposable database using `backend/db/structure.sql` and `specs/005-reliable-delivery/data-model.md`. Verify restored historical mode, pending/processing continuation, legacy raw-history retirement, guarded rollback after new states exist and no historic automatic scheduling. Record evidence in `specs/005-reliable-delivery/quickstart.md`.
- [X] T068 Run all seven opt-in local receiver scenarios, manual replay, and both Redis interruption cases, covering work scheduled before the outage and ten new due items committed during it in `specs/005-reliable-delivery/quickstart.md`. Record safe evidence for SC-001–004, SC-006–007 and SC-008, including attempt origin, timing and final UI status. Keep this exercise outside automated suites.
- [X] T069 Run the filtered performance sample and inspect PostgreSQL plans for both fixture distributions per `specs/005-reliable-delivery/quickstart.md`. If query evidence warrants additional indexes, use `backend/db/migrate/20261208000021_index_reliable_delivery_reports.rb` and update `backend/db/structure.sql`. If indexed reads still miss SC-005 with deep histories, maintain exact per-delivery response sums and counts in `backend/app/services/deliveries/attempt_finalizer.rb` and use them from `backend/app/services/deliveries/metrics_query.rb`. Document and test the rollup fields with their schema migration before use. Re-run both samples and record the SC-005 results.
- [X] T070 Run the backend and frontend gates in `.github/workflows/ci.yml` and `specs/005-reliable-delivery/quickstart.md`, including Phase 3–5 regressions, RSpec, RuboCop, Brakeman, bundler-audit, typecheck, lint, format, Vitest, Playwright, pnpm audit and build. Record pass/fail and any justified exceptions in the quickstart.

## Dependencies & execution order

### Phase dependencies

1. Setup unlocks Foundation. Foundation unlocks story tests and isolated implementation.
2. Complete US1's durable due-work path before integrating policy settings, replay dispatch, or modern recovery. Contract tests, request clients and model fixtures in other stories can be written earlier.
3. Integrate shared US4 reads before replay controls are visible in Delivery Detail or Failed Deliveries. Use persisted fixtures to run US4 independently of all replay mutations.
4. Complete US7 and the final release checks before enabling Phase 6 send behavior in production.

### User story dependencies

| Story | Dependency for integrated completion | Independent verification entry |
| --- | --- | --- |
| US1 | Foundation | T011–T013 with the default policy and stubbed transport |
| US2 | T014 effective policy lookup and snapshot | T020–T021 and a new publication compared with a pre-existing snapshot |
| US3 | T017–T019 claim/dispatch. Shared detail UI integrates at T040. | T026–T028 with persisted failures and controlled receiver stubs |
| US4 | Foundation. T034 provides the replay action integrated in T040. | T035–T036 with seeded attempt and replay history |
| US5 | US3 admission and US4 summaries/detail | T043–T044 with authorized fixtures and a partially committed batch |
| US6 | Foundation for query tests and T045 for the shared report filter. Status production can be validated with fixture rows. | T050–T051 with the known cohort fixture |
| US7 | US1 dispatch, US3 replay admission, and the original Phase 5 fence | T056–T058 with committed attempts and controlled queue interruption |

### Within each story

Write tests against the contract, then implement persistence and service behavior, expose the endpoint, and integrate the validated frontend. Run the story's independent test at its checkpoint. Tasks sharing files such as `backend/config/routes.rb`, `backend/app/models/delivery.rb` or `frontend/src/features/deliveries/delivery-detail-sheet.tsx` should be sequenced even across stories.

### Parallel execution examples

| Story | Disjoint work that can run together once prerequisites are ready |
| --- | --- |
| US1 | T011 scheduler tests, T012 transport tests, and T013 integration tests. After expectations are pinned, T015 retry decisions and T016 safe transport metadata. |
| US2 | T020 API contract tests and T021 component tests. T024 client work can pair with T023 routing work after the interface is pinned. |
| US3 | T026 request tests, T027 service tests and T028 dialog tests. T033 dialog/client can pair with T032 endpoint wiring once replay admission is defined. |
| US4 | T035 API tests and T036 frontend tests. T039 client work can pair with T038 endpoint wiring after summary projection is defined. |
| US5 | T043 backend tests and T044 UI/browser tests. T047 query client can pair with T045 backend failed-list work. |
| US6 | T050 metric request tests and T051 frontend tests. T054 frontend query layer can pair with T053 backend route wiring after the contract is pinned. |
| US7 | T056 worker/ownership tests, T057 sweep/handoff tests and T058 replay authorizations. Serialize implementation where recovery components share files. |

## Implementation strategy

**MVP first** — Complete Setup, Foundation and US1, then demonstrate durable retry scheduling and the success/permanent/exhausted paths on a disposable development stack. Treat US7 send ownership and recovery as a release dependency for turning on automatic retries in production.

**Incremental delivery** — Land policy snapshots and dispatch before settings. Add authoritative history alongside replay, then attach Failed Deliveries and Overview to persisted data. Verify each story with fixtures so it can be reviewed without relying on unrelated UI work.

**Parallel delivery** — Assign scoped backend contracts and frontend tests/client work in parallel when dependencies are ready. Serialize edits to the shared delivery transitions, route config, and delivery detail. Reserve the full regression and receiver runs for the integrated feature.
