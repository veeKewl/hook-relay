---
description: "Dependency-ordered implementation tasks for Phase 5 event ingestion and asynchronous webhook delivery"
---

# Tasks — Phase 5 Event Ingestion & Asynchronous Webhook Delivery

**Input** — [Specification](spec.md), [plan](plan.md), [research](research.md), [data model](data-model.md), [API contract](contracts/events-and-deliveries-api.md), [outbound contract](contracts/outbound-webhooks.md), and [validation guide](quickstart.md).

**Tests** — Write the requested contract and behavior tests before changing their implementation. Use isolated PostgreSQL connections where concurrency matters. Automated tests stub outbound HTTP. The real local receiver and Webhook.site are separate smoke tests.

## Format and Path Conventions

Tasks use `- [ ] TNNN [P] [USn] Description`. Paths are repository-relative. `[P]` marks tasks that can run together after the prerequisites in the dependency section. `[USn]` identifies the user story. Field citations identify entity fields in the data model. The API and outbound contracts define the public behavior. [Data model](data-model.md)

## Phase 1 — Setup (Shared Infrastructure)

- [X] T001 Establish the existing development and test baseline using `compose.yaml`, `backend/config/database.yml`, and `frontend/package.json`. Run the current feature-relevant backend and frontend test suites without real outbound sends, and record pre-existing failures in the implementation report.
- [X] T002 Prepare a scoped test helper for committed fixtures and independent database connections in `backend/spec/support/committed_records.rb` for database races and preserve the default rollback fixture behavior, the outbound network prohibition, and fake Sidekiq in `backend/spec/rails_helper.rb`.

## Phase 2 — Foundational (Blocking Prerequisites)

- [X] T003 Add request-independent persistence specs in `backend/spec/models/event_spec.rb`, `backend/spec/models/delivery_spec.rb`, and `backend/spec/models/delivery_attempt_spec.rb` covering object payloads, invalid tenant references, existing uniqueness, invalid delivery state or attempt count, and nullable legacy timing.
- [X] T004 Add reversible, concurrent-safe unique parent indexes in `backend/db/migrate/20261208000006_index_delivery_tenant_parents.rb` and staged same-application foreign keys and valid-state/object checks in `backend/db/migrate/20261208000007_add_delivery_integrity_constraints.rb` and `backend/db/migrate/20261208000008_validate_delivery_integrity_constraints.rb`. Audit existing rows before validating, preserve baseline uniqueness, and use [data-model.md](data-model.md#logical-delivery) for `LogicalDelivery.id`, `LogicalDelivery.event_id`, `LogicalDelivery.webhook_endpoint_id`, `LogicalDelivery.application_id`, `LogicalDelivery.status`, `LogicalDelivery.attempts_count` and [data-model.md](data-model.md#event) for `Event.id`, `Event.application_id`, `Event.payload`, and `Event.idempotency_key`.
- [X] T005 Add nullable send, closure, and request timestamps and scan indexes in `backend/db/migrate/20261208000009_add_delivery_send_tracking.rb`. Add the cutover for unfinished legacy attempts after old workers are drained in `backend/db/migrate/20261208000010_mark_legacy_processing_attempts.rb`, document any irreversible data marking, and regenerate `backend/db/structure.sql`. Follow [data-model.md](data-model.md#attempt) for `DeliveryAttempt.send_authorized_at`, `DeliveryAttempt.transport_closed_at`, and `DeliveryAttempt.request_started_at`, [data-model.md](data-model.md#logical-delivery) for `LogicalDelivery.status`, `LogicalDelivery.last_enqueued_at`, and `LogicalDelivery.last_attempt_started_at`, and [data-model.md](data-model.md#migration-and-rollout) for cutover sequencing.

**Checkpoint** — Up/down migrations and tenant-integrity checks work against isolated PostgreSQL. Baseline IDs and history remain usable.

## Phase 3 — User Story 1 - Publish an event safely (P1, MVP)

**Goal** — Persist one authorized, validated publication and return acceptance independent of the destination and queue.

**Independent test** — Hold a destination response and make a queue call fail if invoked. Submit ten concurrent matching requests with one key, then submit changed data and a second application's copy. Check 202, a single original event ID and fan-out, 409 on conflict, and independent acceptance in the other application.

### Tests

- [X] T006 [P] [US1] Pin external publication in `backend/spec/requests/api/v1/event_ingestion_spec.rb`. Cover auth precedence, revoked keys, identity spoofing, archived apps, supported types, malformed JSON, missing/non-object data, actual byte bounds including streamed bodies, invalid keys, 202/409/413/422, and no Redis or HTTP dependency on acceptance.
- [X] T007 [P] [US1] Pin dashboard test-publish in `backend/spec/requests/api/v1/applications/events_spec.rb`. Cover workspace isolation, path identity, identical validation bounds and error envelopes, and shared idempotency with the external route.
- [X] T008 [P] [US1] Add catalog/allowlist regression coverage in `backend/spec/requests/api/v1/event_types_spec.rb` and concurrent, conflicting and equivalent replay cases in `backend/spec/services/events/publisher_spec.rb`. Cover property order, array order, different credentials, and replays after support changes.

### Implementation

- [X] T009 [P] [US1] Register an early route-scoped byte gate in `backend/config/application.rb` and `backend/app/middleware/event_publish_body.rb`. Capture bounded bytes or overflow privately and prevent Rails parameter parsing/logging of the original body. Keep final responses behind authorization per the [publishing contract](contracts/events-and-deliveries-api.md#publish).
- [X] T010 [P] [US1] Add shared syntax, shape, and key validation in `backend/app/services/events/publish_input.rb` and protect sensitive values in `backend/config/initializers/filter_parameter_logging.rb`. Follow [data-model.md](data-model.md#event) for `Event.event_type`, `Event.payload`, and `Event.idempotency_key`, and use the wire rules in the [publishing contract](contracts/events-and-deliveries-api.md#publish).
- [X] T011 [P] [US1] Add `task.completed` to `backend/app/models/event_type.rb`, keep explicit allowlists authoritative in `backend/app/models/application.rb`, and preserve existing workspace and key associations. Follow [data-model.md](data-model.md#application-endpoint-and-subscription) for `Application.supported_event_types` and `Application.workspace_id`, and [data-model.md](data-model.md#event) for `Event.event_type`.
- [X] T012 [US1] Implement application-scoped replay and conflict arbitration on the existing partial unique index in `backend/app/services/events/publisher.rb` and keep new-event model validation in `backend/app/models/event.rb`. Handle only the idempotency uniqueness violation as a replay race, lock publication against concurrent archive/type changes, and remove Redis calls from the request path. Follow [data-model.md](data-model.md#event) for `Event.id`, `Event.application_id`, `Event.created_at`, `Event.event_type`, `Event.payload`, and `Event.idempotency_key`.
- [X] T013 [US1] Wire the shared body and publication paths through `backend/app/controllers/api/v1/event_ingestion_controller.rb` and `backend/app/controllers/api/v1/applications/events_controller.rb`. Preserve existing credential boundaries, envelopes, and accepted-event serialization.

**Checkpoint** — Validate publication independently using request and service specs. Enable durable dispatch before releasing the queue-independent publisher to live traffic.

## Phase 4 — User Story 2 - Deliver to eligible subscribers and recover from interruptions (P1)

**Goal** — Create unique, tenant-safe deliveries and recover committed work without overlapping sends.

**Independent test** — Publish against a seeded mix of endpoint states and subscriptions. Stub an enqueue outage and exercise the sweeper. Pause workers before and after authorization, run recovery, and verify resend eligibility, terminal unknown outcomes, and late-result fencing.

### Tests

- [X] T014 [P] [US2] Exercise atomic fan-out in `backend/spec/services/events/publisher_spec.rb` and subscription uniqueness/lifecycle in `backend/spec/models/event_subscription_spec.rb`. Cover same-app exact matching, disabled/archived/deleted endpoints, workspace and application isolation, stable captured destinations, zero matches, rollback, and concurrent matching.
- [X] T015 [P] [US2] Cover failed enqueue, lost job, restored dispatch, expired recovery, and competing sweepers in `backend/spec/services/deliveries/sweeper_spec.rb`. Use committed delivery records. Block the Redis enqueue double and verify the PostgreSQL deadline pass still terminalizes expired attempts on time.
- [X] T016 [P] [US2] Exercise ownership in `backend/spec/models/delivery_spec.rb` and `backend/spec/jobs/delivery_job_spec.rb` with concurrent claims, pre-authorization fencing, durable closure proof, legacy and ambiguous send authorization, stale recovery, late completion, and terminal duplicate jobs. Pause an authorized sender after the final pre-write check and expire the attempt. Assert no replacement send, no overlapping outbound calls, no late overwrite, and no extra default retries even if the original send completes.

### Implementation

- [X] T017 [P] [US2] Implement one-statement matching and transactional fan-out in `backend/app/services/events/publisher.rb`. Write only eligible endpoint snapshots and preserve existing lifecycle and uniqueness rules in `backend/app/models/event_subscription.rb` and `backend/app/models/webhook_endpoint.rb`. Follow [data-model.md](data-model.md#application-endpoint-and-subscription) for `WebhookEndpoint.application_id`, `WebhookEndpoint.status`, `EventSubscription.webhook_endpoint_id`, and `EventSubscription.event_type`, and [data-model.md](data-model.md#logical-delivery) for `LogicalDelivery.id`, `LogicalDelivery.event_id`, `LogicalDelivery.webhook_endpoint_id`, `LogicalDelivery.application_id`, `LogicalDelivery.destination_url`, `LogicalDelivery.status`, `LogicalDelivery.created_at`, and `LogicalDelivery.updated_at`.
- [X] T018 [US2] Implement delivery-row-first claim, one-use send authorization, proof of closure, current-attempt-only completion, and deadline-based terminalization in `backend/app/models/delivery.rb` and `backend/app/models/delivery_attempt.rb`. Follow [data-model.md](data-model.md#logical-delivery) for `LogicalDelivery.status`, `LogicalDelivery.current_attempt_id`, `LogicalDelivery.attempts_count`, `LogicalDelivery.last_attempt_started_at`, and `LogicalDelivery.updated_at`, and [data-model.md](data-model.md#attempt) for `DeliveryAttempt.id`, `DeliveryAttempt.delivery_id`, `DeliveryAttempt.attempt_number`, `DeliveryAttempt.started_at`, `DeliveryAttempt.send_authorized_at`, `DeliveryAttempt.transport_closed_at`, `DeliveryAttempt.completed_at`, `DeliveryAttempt.outcome`, and `DeliveryAttempt.error_category`.
- [X] T019 [P] [US2] Implement bounded pending dispatch, expiring enqueue suppression, failed/ambiguous queue handling, and a separately scheduled, bounded PostgreSQL-only deadline pass in `backend/app/services/deliveries/sweeper.rb` and `backend/config/initializers/sidekiq.rb`. Bound Redis work outside database checkouts, reserve pool capacity for both loops in `backend/config/database.yml` and `compose.yaml`, and keep deadline processing independent of stalled queue writes. Follow [data-model.md](data-model.md#logical-delivery) for `LogicalDelivery.last_enqueued_at` and `LogicalDelivery.last_attempt_started_at`, and [data-model.md](data-model.md#state-and-ownership) for the ownership transitions.
- [X] T020 [P] [US2] Wire `backend/app/jobs/delivery_job.rb` and `backend/app/services/deliveries/dispatcher.rb` to the send authorization and closure protocol. Enter the client only after a confirmed authorization, keep Sidekiq retries at zero, and record safe job failures. Follow [data-model.md](data-model.md#attempt) for `DeliveryAttempt.send_authorized_at` and `DeliveryAttempt.transport_closed_at`.

**Checkpoint** — Verify that rollback leaves no work, pending rows survive queue failure, and a paused or disconnected worker cannot cause an overlapping replacement send.

## Phase 5 — User Story 3 - Receive, verify, and diagnose an actual webhook (P1)

**Goal** — Send a verifiable signed POST through the shared safe transport and persist accurate, safe diagnostics.

**Independent test** — Use resolver/transport doubles and WebMock. Assert which destination reaches the connection boundary, verify the exact signed bytes, and compare persisted outcomes against controlled HTTP/network results.

### Tests

- [X] T021 [P] [US3] Extend the defensive transport contract in `backend/spec/services/deliveries/safe_request_client_spec.rb` and destination registration regression tests in `backend/spec/requests/api/v1/endpoints_spec.rb`. Cover public HTTPS, unsafe resolutions and actual peer mismatch, proxy and redirect rejection, exact development exceptions, IPv4/IPv6, deadlines, posted bytes, valid status codes, and connection/protocol failures without real network traffic.
- [X] T022 [P] [US3] Add signing and dispatch contract cases in `backend/spec/services/deliveries/signer_spec.rb` and `backend/spec/services/deliveries/dispatcher_spec.rb`. Cover the additive event ID, exact-body HMAC, rotation, missing usable secret, timestamp/version/tampering checks, actual request time, stable delivery identifiers, and secret-safe outcome logs.
- [X] T023 [P] [US3] Add workspace authorization and history safety contract tests in `backend/spec/requests/api/v1/events_spec.rb`, `backend/spec/requests/api/v1/deliveries_spec.rb`, and `backend/spec/requests/api/v2/deliveries_spec.rb`. Test scoped list/detail, v1 behavior before retirement and 410 afterward, and v2 origin and attempt metadata with no raw excerpts, publisher payloads, or managed credentials.

### Implementation

- [X] T024 [P] [US3] Enforce shared, canonical destination rules and exact development receiver scope in `backend/app/lib/destination_safety.rb`, `backend/app/validators/safe_destination_url_validator.rb`, and `.env.example`. Follow [data-model.md](data-model.md#logical-delivery) for `LogicalDelivery.destination_url` and the [outbound contract](contracts/outbound-webhooks.md).
- [X] T025 [US3] Harden `backend/app/services/deliveries/safe_request_client.rb` with validated direct dialing, peer and hostname checks, explicit proxy/redirect/retry settings, a complete monotonic deadline, guaranteed transport closure, actual status and request time, and safe fixed diagnostics. Follow [data-model.md](data-model.md#attempt) for `DeliveryAttempt.request_started_at`, `DeliveryAttempt.transport_closed_at`, `DeliveryAttempt.http_status`, `DeliveryAttempt.duration_ms`, `DeliveryAttempt.error_category`, and `DeliveryAttempt.response_excerpt`.
- [X] T026 [US3] Build and sign the outgoing body once in `backend/app/services/deliveries/dispatcher.rb` and `backend/app/services/deliveries/signer.rb`. Use the endpoint's current encrypted secret or report rotation required, stop raw excerpt capture at the privacy cutover, and persist authoritative outcomes and structured metadata through `backend/app/models/delivery.rb` and `backend/app/models/delivery_attempt.rb`. Follow [data-model.md](data-model.md#application-endpoint-and-subscription) for `WebhookEndpoint.signing_secret_ciphertext` and `WebhookEndpoint.secret_rotated_at`, and [data-model.md](data-model.md#attempt) for `DeliveryAttempt.request_started_at`, `DeliveryAttempt.completed_at`, `DeliveryAttempt.outcome`, `DeliveryAttempt.http_status`, `DeliveryAttempt.duration_ms`, `DeliveryAttempt.error_category`, and `DeliveryAttempt.response_excerpt`.
- [X] T027 [US3] Add v2 history routes in `backend/config/routes.rb` and the safe historical projection in `backend/app/controllers/api/v2/deliveries_controller.rb`. Keep `backend/app/controllers/api/v1/deliveries_controller.rb` compatible during private migration, then retire those reads with authenticated 410 at the cutover. Preserve authorized JSON reads in `backend/app/controllers/api/v1/events_controller.rb` and exclude publisher data and HookRelay-managed secrets from logs and diagnostics. Follow [data-model.md](data-model.md#logical-delivery) for `LogicalDelivery.destination_url`, `LogicalDelivery.created_at`, and `LogicalDelivery.updated_at` and [data-model.md](data-model.md#attempt) for `DeliveryAttempt.destination_url`, `DeliveryAttempt.request_started_at`, `DeliveryAttempt.completed_at`, `DeliveryAttempt.http_status`, and `DeliveryAttempt.response_excerpt`.
- [X] T028 [P] [US3] Update the receiver-verification example, freshness and deduplication guidance, and unknown-outcome wording in `frontend/src/features/documentation/documentation-page.tsx` using the [outbound contract](contracts/outbound-webhooks.md).

**Checkpoint** — The transport, job and read endpoint specs agree on the actual result. Known failure stays terminal and unsafe destinations never reach POST.

## Phase 6 — User Story 4 - Publish and inspect delivery in the dashboard (P1)

**Goal** — Make Events and Deliveries show validated current server data without manual refresh.

**Independent test** — Publish through the dashboard with intercepted API responses moving Processing to terminal. Leave Events detail and Deliveries views open and confirm visible outcomes update within five seconds while application scoping and filters stay intact.

### Tests

- [X] T029 [P] [US4] Add Events boundary, empty/error, test-publish, detail-refresh, and application switching regressions in `frontend/src/features/events/events-page.test.tsx` and `frontend/src/features/events/event-detail-sheet.test.tsx`.
- [X] T030 [P] [US4] Add real delivery list/detail regressions for in-flight, terminal, invalid data, status-filter changes and safe diagnostics in `frontend/src/features/deliveries/deliveries-page.test.tsx` and `frontend/src/features/deliveries/delivery-detail-sheet.test.tsx`.
- [X] T031 [P] [US4] Convert `frontend/e2e/event-delivery.spec.ts` to deterministic API interception with authorized dashboard test publish, stored payload, automatic status refresh, recorded HTTP status, and explicit failure scenarios from controlled fixtures. Preserve receiver validation as the separate manual procedure.

### Implementation

- [X] T032 [US4] Add Zod schemas at `frontend/src/features/events/schemas.ts` and `frontend/src/features/deliveries/schemas.ts`, use them in `frontend/src/lib/api/events.ts` and `frontend/src/lib/api/deliveries.ts`, validate feature errors via `frontend/src/lib/api/http-client.ts`, and keep `frontend/src/lib/api/types.ts` aligned with the [publishing and history contract](contracts/events-and-deliveries-api.md). Use v2 for delivery reads and retain v1 event routes. Accept nullable timing per [data-model.md](data-model.md#attempt) for `DeliveryAttempt.request_started_at`. Replace full destination and excerpt display with v2 safe origin and fixed diagnostics.
- [X] T033 [P] [US4] Update scoped Events queries and views in `frontend/src/features/events/queries.ts`, `frontend/src/features/events/events-page.tsx`, `frontend/src/features/events/event-detail-sheet.tsx`, and `frontend/src/features/events/publish-event-dialog.tsx`. Refresh unfinished embedded deliveries, preserve scoped filters, show `task.completed` using feature-local sample data, and distinguish acceptance from delivery.
- [X] T034 [P] [US4] Update Deliveries queries, list, details and attempt timeline in `frontend/src/features/deliveries/queries.ts`, `frontend/src/features/deliveries/deliveries-page.tsx`, `frontend/src/features/deliveries/delivery-detail-sheet.tsx`, `frontend/src/features/deliveries/attempt-timeline.tsx`, and `frontend/src/features/deliveries/status-badges.tsx`. Refresh relevant lists and details with filters/pagination intact and render actual status, request time and safe failure guidance without changing mock pages.

**Checkpoint** — Both views refresh against real API-shaped records, preserve filter scope, and never display a successful delivery based only on acceptance.

## Phase 7 — User Story 5 - Prove delivery to a local and an external receiver (P1)

**Goal** — Produce correlated manual acceptance evidence with synthetic `task.completed` events.

**Independent test** — Compare captured IDs, signatures, and status codes with the stored attempt and dashboard in separate local and public exercises.

### Tests and implementation

- [X] T035 [P] [US5] Write socket-free tests in `backend/spec/services/deliveries/dev_receiver_verification_spec.rb` against the actual development receiver verifier. Exercise fresh valid input and tampered body, stale timestamp, wrong version, and wrong secret. Load only the verification function or module and keep the receiver server stopped.
- [X] T036 [P] [US5] Harden the opt-in verification receiver in `dev-webhook-receiver/receiver.rb`, restrict the host port binding in `compose.yaml`, and update `dev-webhook-receiver/README.md`. Use one verifier in `dev-webhook-receiver/signature_verification.rb` for the receiver and T035. Verify the version, freshness and exact signed bytes, capture only necessary synthetic request fields, and keep configurable response codes.
- [X] T037 [US5] Run the manual controlled receiver and queue outage procedures in `specs/004-verify-webhook-delivery/quickstart.md`. Verify 200 and 500, matching IDs, signature, idempotency, dashboard updates, no delivery for disabled endpoint, and queue recovery. Record sanitized results in the implementation report.
- [X] T038 [US5] Run the manual Webhook.site procedure in `specs/004-verify-webhook-delivery/quickstart.md` with the operator-supplied destination and a disposable key/secret. Record matching event and delivery IDs, verified signature, and the actual 2xx status without exposing the inspection URL or credentials.

## Phase 8 — Polish and Cross-Cutting Concerns

- [X] T039 [P] Add the missing constitution-required frontend formatting, dependency audit, and stubbed Playwright checks in `.github/workflows/ci.yml`. Keep the existing Rails checks and run browser tests without outbound webhooks.
- [X] T040 [P] Record the durable handoff, sender authorization, worker and API cutover/rollback order, and unknown-outcome decision in `README.md` and align integration guidance in `specs/004-verify-webhook-delivery/quickstart.md`.
- [X] T041 Run the complete validation matrix in `specs/004-verify-webhook-delivery/quickstart.md`, including the Phase 3 and 4 regressions, RSpec, RuboCop, Brakeman, bundler-audit, TypeScript, ESLint, formatting, Vitest, Playwright, pnpm audit and build. Report schema migration and smoke-test evidence separately from automated results.

## Dependencies and Execution Order

| Stage | Dependency |
| --- | --- |
| Setup and Foundation | T001–T002 before T003–T005. Run migrations in sequence |
| US1 publication | After Foundation. Tests T006–T008 run in parallel. T009–T011 can proceed together after the tests are in place. T012 follows T010–T011. T013 follows T009 and T012 |
| US2 fan-out and recovery | After US1 because T014/T017 extend the same publication files. Tests T014–T016 run in parallel. T017 can run alongside the ownership implementation T018. T019 and T020 can run together after T018 |
| US3 transport and outcomes | After the US2 ownership interface is implemented. Tests T021–T023 run in parallel. T024 and T028 can proceed together. T025 follows T024, T026 follows T020/T025, and T027 follows T026 |
| US4 dashboard | Tests T029–T031 can be written against the fixed contracts after Foundation. T032 can use contract fixtures. T033–T034 can run in parallel after T032. Complete integrated verification after US1–US3 |
| US5 manual verification | Write T035 against the verifier contract. T036 follows T035 and T024 and can run alongside T033/T034 once US3 establishes the transport contract. T037 follows US1–US4 and T036. T038 follows T037, using a separate destination and synthetic publications |
| Polish and release | T039 follows T031. T040 follows the ownership and rollout design. T041 follows automated-test and implementation work, including T039. T037 and T038 provide separate release evidence and do not block the automated gate |

### Parallel Execution Examples

- **US1** — Add external, dashboard and publisher contract specs in parallel (T006–T008).
- **US2** — Add fan-out, sweeper and send-ownership specs in parallel (T014–T016). Complete sweeper and worker wiring together after the state model is ready (T019–T020).
- **US3** — Add transport, signing and read-side contract specs in parallel (T021–T023).
- **US4** — Add Events, Deliveries and browser specs in parallel (T029–T031), then implement the two query and UI slices in parallel (T033–T034).
- **US5** — Write the verifier tests (T035) while dashboard implementation finishes, then prepare the receiver (T036). Verify the local stack before running the public smoke test.

## Implementation Strategy

Use US1 as the first reviewable MVP, verified at the publish boundary with the queue and HTTP stubbed. Integrate US2 before deploying publication changes to a live queue. Then complete US3 and US4, use US5 to verify the full lifecycle, and close with CI and rollout validation. Publish the implementation with safe local and external evidence and preserve the existing endpoint, subscription, and signing-secret management behavior.

## Phase 9: Convergence

- [X] T042 CRITICAL — Preserve the legacy v1 delivery-history error enum during the private migration window in `backend/app/controllers/api/v1/deliveries_controller.rb`. Map newly classified failures to the compatible v1 category and retain the precise v2 category. Pin both responses with request specs in `backend/spec/requests/api/v1/deliveries_spec.rb` and `backend/spec/requests/api/v2/deliveries_spec.rb` per Constitution IV and T027 (contradicts)
- [X] T043 Constrain the current-attempt reference to an attempt owned by the same delivery with a staged, reversible PostgreSQL migration in `backend/db/migrate/`. Audit existing pointers before validation, qualify attempt lookup in `backend/app/services/deliveries/sweeper.rb`, and add persistence and sweep coverage for invalid ownership in `backend/spec/models/delivery_spec.rb` and `backend/spec/services/deliveries/sweeper_spec.rb` per FR-006 and T018 (partial)
- [X] T044 Preserve accepted JSON number precision through ingestion, persistence and replay comparison in `backend/app/services/events/publish_input.rb` and `backend/app/services/events/publisher.rb`. Reject values outside the supported storage range with structured 422. Verify exact replays and distinct nearby decimals returning 409, without changing the accepted event envelope, in `backend/spec/requests/api/v1/event_ingestion_spec.rb` and `backend/spec/requests/api/v1/applications/events_spec.rb` per FR-002–004 and SC-002 (partial)
- [X] T045 Redact configured destination URLs from endpoint request, model and SQL logs in `backend/config/initializers/filter_parameter_logging.rb` and `backend/app/models/webhook_endpoint.rb`. Keep the authorized endpoint configuration response intact. Cover creation and editing with a synthetic sensitive URL component in `backend/spec/requests/api/v1/endpoints_spec.rb` per FR-014, SC-005 and T027 (partial)
- [X] T046 Make definitively failed enqueue reservations eligible on the next sweep using a marker-checked release, keep expiry for successful or ambiguous handoffs, and order deadline batches by effective expiry in `backend/app/services/deliveries/sweeper.rb`. Cover both recovery deadlines, reservation races and definite versus ambiguous submission outcomes in `backend/spec/services/deliveries/sweeper_spec.rb` per FR-007, FR-009, T015 and T019 (partial)
- [X] T047 Add a schema-readiness check for delivery processing at Sidekiq startup in `backend/config/initializers/sidekiq.rb`. Provide the explicit Compose migration and restart sequence in `README.md` and `specs/004-verify-webhook-delivery/quickstart.md`, and verify stale-schema startup cannot run delivery work per the plan’s worker rollout sequence, T005 and T039 (partial)
- [X] T048 Expand socket-free transport regression coverage in `backend/spec/services/deliveries/safe_request_client_spec.rb` for a valid 4xx response, malformed responses, and exhaustion of the single deadline across DNS, connection and response processing per FR-017 and T021 (partial)

## Phase 10: Convergence

- [X] T049 Preserve the exact JSON numbers entered in the dashboard test event dialog when sending its validated payload to Rails, and present the stored JSON payload without numeric rounding in the event detail view. Use `frontend/src/features/events/publish-event-dialog.tsx`, `frontend/src/features/events/event-detail-sheet.tsx`, and `frontend/src/lib/api/events.ts` with the existing authorization and validation boundaries. Add browser and view regressions for distinct nearby decimals and a large integer in `frontend/e2e/event-delivery.spec.ts` and `frontend/src/features/events/event-detail-sheet.test.tsx` per FR-014, FR-015, T033 and T044 (partial)
