---
description: "Local-first implementation tasks for Phase 7 production readiness and portfolio deployment"
---

# Tasks — Phase 7 Production Readiness & Public Portfolio Deployment

**Input** — [Specification](spec.md), [plan](plan.md), [research](research.md), [data model](data-model.md), [rehearsal guide](quickstart.md), and the [access](contracts/access-and-demo.md), [deployment](contracts/deployment.md), and [recovery](contracts/recovery-and-retention.md) contracts.

**Format** — `- [ ] TNNN [P?] [USn?] Description with exact repository-relative paths`. `[P]` permits parallel work after the task's explicit prerequisites and the shared foundation pass. Write story tests before the corresponding changes and confirm that new regression cases fail for the intended reason. Stub outbound sends in automation. Record actual observations separately from plans, estimates, and cloud-dependent evidence.

## Phase 1 — Setup

- [X] T001 [P] Capture the current revision, actual versions, existing development stack settings, and baseline test/scan outcomes or blockers in `specs/006-production-portfolio-release/evidence/baseline.md`. Check `compose.yaml`, `Makefile`, and `.github/workflows/ci.yml` using project-local tools.
- [X] T002 [P] Freeze the route, principal, version, sensitive operation, and outbound-send inventories from `backend/config/routes.rb`, `backend/app/controllers/concerns/authenticates_workspace.rb`, and `backend/app/jobs/delivery_job.rb` in `docs/security/route-inventory.md` (FR-008).
- [X] T003 [P] Define sanitized evidence fields, required owner and release references, and local/live status in `specs/006-production-portfolio-release/evidence/README.md`. Reserve serial migration ownership and assign disjoint implementation paths using `backend/db/structure.sql` and the [plan](plan.md).

## Phase 2 — Shared foundation

- [X] T004 [P] Define production secret and settings inputs with placeholder-only `production/.env.example` and required-setting validation in `backend/config/initializers/production_settings.rb`. Include key rotation/version references, secure proxy and host settings, and explicit rehearsal safeguards (FR-009, FR-012).
- [X] T005 [P] Add distinct typed live/demo build entry points in `frontend/vite.config.ts` and `frontend/src/lib/api/runtime.ts`. Keep strict TypeScript, existing component structure, validated boundary data, and separate artifacts without public credentials (FR-004, FR-011, FR-023).
- [X] T006 [P] Prepare stubs, synthetic workspace fixtures and a deny-by-default automated transport harness in `backend/spec/support/stub_http_peer.rb`, `backend/spec/support/operator_auth_helper.rb`, and `frontend/e2e/operator-management.spec.ts`. Add fixture-only build, trust and route-test settings in `production/rehearsal.env.example`; keep real network exercises separate from automated tests (FR-014, FR-017).

**Checkpoint** — Complete setup and foundation before story coding. Keep production changes out of the root development Compose stack.

## Phase 3 — US1 Secure management, event publishing, and delivery (P1)

**Independent test** — Provision and revoke operators across two workspaces, check all credential classes and route versions, and exercise the stubbed signature/destination matrix and concurrent quota limits.

### Tests

- [X] T007 [P] [US1] Write request tests for private session paths, login throttling, cookie and CSRF guarantees, workspace selection, next-request revocation, and public denial in `backend/spec/requests/api/v1/operator_sessions_spec.rb` (FR-001, FR-004, SC-001).
- [X] T008 [P] [US1] Extend route-by-route tests for missing/foreign principals, disabled keys, key rotation, audit attribution, console publishing, nested/bulk requests, versions, and queued ownership in `backend/spec/requests/production_authorization_spec.rb` (FR-002, FR-003, SC-001).
- [X] T009 [P] [US1] Add stubbed tests for production destination policy, approved peer and TLS verification, redirect denial, bounded reads/timeouts, retries and replays, signing rotation and tampering, and credential redaction in `backend/spec/services/deliveries/production_transport_spec.rb` (FR-005, FR-006, SC-002).
- [X] T010 [P] [US1] Add exact-limit, concurrent, separate-scope, unavailable limiter, over-size/slow-body, fan-out and replay-budget request/service tests in `backend/spec/requests/api/v1/production_admission_spec.rb` (FR-007).
- [X] T011 [P] [US1] Write private management browser tests for sign-in, workspace isolation, logout, revocation, and query-cache clearing in `frontend/e2e/operator-management.spec.ts` (FR-001, FR-002, FR-004).

### Implementation

- [X] T012 [US1] Add additive identity tables and constraints in `backend/db/migrate/` and `backend/app/models/operator.rb`, `backend/app/models/workspace_membership.rb`, and `backend/app/models/operator_session.rb`. Implement [data-model.md](data-model.md#canonical-field-identifiers) fields `Operator.id`, `Operator.normalized_email`, `Operator.password_digest`, `Operator.disabled_at`, `Operator.credential_version`, `Operator.created_at`, `Operator.updated_at`, `Operator.operations_maintainer`, `WorkspaceMembership.operator_id`, `WorkspaceMembership.workspace_id`, `WorkspaceMembership.granted_at`, `WorkspaceMembership.revoked_at`, `OperatorSession.token_digest`, `OperatorSession.operator_id`, `OperatorSession.selected_workspace_id`, `OperatorSession.credential_version`, `OperatorSession.created_at`, `OperatorSession.last_seen_at`, `OperatorSession.expires_at`, and `OperatorSession.revoked_at` (FR-001).
- [X] T013 [US1] Implement maintainer-only provisioning, membership changes, infrastructure maintainer grant/revocation, credential reset, session invalidation and attributable audit in `backend/lib/tasks/operators.rake` and `backend/app/models/audit_record.rb`. Apply [data-model.md](data-model.md#canonical-field-identifiers) fields `AuditRecord.actor_kind`, `AuditRecord.actor_id`, `AuditRecord.workspace_id`, `AuditRecord.application_id`, `AuditRecord.action`, `AuditRecord.target_id`, `AuditRecord.created_at`, `AuditRecord.outcome`, and `AuditRecord.request_id` (FR-001, FR-003).
- [X] T014 [US1] Add private CSRF and session endpoints in `backend/app/controllers/api/v1/operator_sessions_controller.rb` and `backend/config/routes.rb`. Authenticate management with current membership in `backend/app/controllers/concerns/authenticates_workspace.rb`. Reject the legacy workspace token in production and preserve approved development/test behavior (FR-001, FR-004).
- [X] T015 [US1] Apply the authorization inventory at versioned action and queued-work boundaries, including explicit foreign-scope denial and versioned replacements for breaking responses. Preserve publish-key isolation and audit key lifecycle in `backend/app/controllers/concerns/authenticates_application_api_key.rb`, `backend/app/controllers/api/v1/application_api_keys_controller.rb`, `backend/app/controllers/api/v3/delivery_reads_controller.rb`, and the remaining entries in `docs/security/route-inventory.md` (FR-002, FR-003).
- [X] T016 [US1] Harden the shared safe transport, key recovery/rotation handling, and safe diagnostics where the tests identify gaps in `backend/app/lib/destination_safety.rb`, `backend/app/services/deliveries/safe_request_client.rb`, `backend/app/services/deliveries/signer.rb`, and `backend/app/services/deliveries/diagnostics.rb` (FR-005, FR-006).
- [X] T017 [US1] Implement bounded PostgreSQL admission and quota enforcement in `backend/app/models/admission_usage.rb` and `backend/app/services/events/publisher.rb`, including lock ordering, transactional debits and reconciliation. Wire ingress and endpoint quotas into `backend/config/initializers/rack_attack.rb`, `backend/app/middleware/event_publish_body.rb`, and `backend/app/controllers/api/v1/endpoints_controller.rb`. Apply [data-model.md](data-model.md#canonical-field-identifiers) fields `AdmissionUsage.scope`, `AdmissionUsage.window`, `AdmissionUsage.event_count`, and `AdmissionUsage.payload_bytes`. Retain existing scheduled retry, replay and bulk caps, and reject new work safely when limits cannot be checked (FR-007).
- [X] T018 [US1] Implement private sign-in, workspace selection, session rotation, safe error states and query-cache reset using `frontend/src/features/operator/operator-session.tsx`, `frontend/src/lib/api/http-client.ts`, and `frontend/src/routes/router.tsx`. Keep management same-origin and remove production credential build inputs (FR-001, FR-004).
- [X] T019 [US1] Run the access, signing and isolation matrix and record security findings with owner, disposition and evidence in `specs/006-production-portfolio-release/evidence/security.md` (FR-008, SC-001, SC-002). Resolve or retain an explicit release blocker.

## Phase 4 — US2 Run production configuration predictably (P1)

**Independent test** — Start a production-configured fixture stack, omit a required secret, interrupt dependencies, rehearse shutdown and migrations, and exercise browser failures and accessible layouts.

- [X] T020 [P] [US2] Write service/request and browser failure tests in `backend/spec/requests/api/v1/readiness_spec.rb` and `frontend/e2e/production-errors.spec.ts` for degraded readiness, minimal service-probe responses, safe errors, loading, keyboard use, and small-screen flows (FR-009, FR-011).
- [X] T021 [P] [US2] Configure explicit Rails hosts, trusted proxy, TLS, safe exceptions, web request deadlines and PostgreSQL budgets using `backend/config/environments/production.rb`, `backend/config/puma.rb`, `backend/config/database.yml`, and `backend/config/initializers/cors.rb` (FR-009).
- [X] T022 [P] [US2] Configure Sidekiq concurrency, drain/shutdown, and queue timeouts in `backend/config/sidekiq.yml` and `backend/config/initializers/sidekiq.rb`. Draft the local manual release and rollback commands from the deployment contract in `production/README.md`, including migration ordering, health checks, backup/restore and project-scoped retraction (FR-010).
- [X] T023 [US2] Add internal minimal liveness/readiness probes and private maintainer-only readiness details, separating admission and queue readiness in `backend/app/controllers/api/v1/health_controller.rb`, `backend/app/controllers/api/v1/readiness_controller.rb`, and `backend/config/routes.rb` after T014. Cover unhealthy dependencies without violating durable Redis-outage intake (FR-009).
- [X] T024 [US2] Configure real static build and fallback error UI in `frontend/vite.config.ts`, `frontend/src/routes/router.tsx`, and `frontend/src/routes/production-error-boundary.tsx` after T018. Check response validation, focus, WCAG 2.1 AA critical flows and responsive delivery states (FR-011).
- [ ] T025 [US2] Rehearse fresh/populated migration, incompatible rollback refusal and recovery, web/worker shutdown, and safe operator failure behavior. Record results in `specs/006-production-portfolio-release/evidence/configuration.md` after US3 packaging and T049 (SC-003).

## Phase 5 — US3 Deploy the production stack in isolation (P1)

**Independent test** — Boot the rehearsal project while another service occupies port 3000, verify the port and route matrix, recreate containers, and inspect their persistent state.

- [X] T026 [P] [US3] Draft production Compose and ingress contract checks in `production/bin/check-ingress` and `production/bin/check-compose`. Test known/unknown hosts, exact canonical intake match, gated/private routes, health exposure, disposable secrets, and scope isolation (FR-012, FR-013).
- [X] T027 [P] [US3] Build the production Rails and static images with pinned dependencies, non-root where feasible, correct startup, and sanitized contexts in `backend/Dockerfile`, `backend/bin/docker-entrypoint`, `frontend/Dockerfile`, and `frontend/.dockerignore` (FR-012).
- [X] T028 [US3] Implement scoped production and rehearsal services, explicit migration, restart/health policies, volume mount validation, resource caps, and Redis persistence in `production/compose.yaml` and `production/redis/redis.conf` after T021–T023 and T027 (FR-010, FR-012, FR-013).
- [X] T029 [US3] Implement gated and open Caddy configs in `production/caddy/Caddyfile.gated` and `production/caddy/Caddyfile.public`. Enforce exact public publish routing, private TLS/Tunnel binding, rejection of untrusted proxy context, demo-only static ingress/CSP and transport headers; verify the separate egress network controls in `production/README.md` (FR-004, FR-005, FR-011, FR-013).
- [ ] T030 [US3] Run Compose/ingress checks and build/boot verification where feasible on Linux ARM64 and AMD64. Compare preserved IDs and queue/database data after recreation, and verify project-scoped teardown and unchanged local development. Record results in `specs/006-production-portfolio-release/evidence/compose.md` (SC-003).

## Phase 6 — US4 Gate changes and release immutable builds (P1)

**Independent test** — Run the PR matrix with synthetic fixtures, then rehearse a rejected release and rollback using recorded images and a failing health probe.

- [ ] T031 [US4] Extend `.github/workflows/ci.yml` with required TypeScript, ESLint, Prettier, Vitest, frontend build, Playwright, RSpec, RuboCop, Brakeman, dependency audits, production image build, and representative worker/integration verification using synthetic fixtures and stubbed automated sends. Run pipeline verification after T030 (FR-014, SC-003).
- [X] T032 [P] [US4] Define a protected, manually triggered build/publish-only pipeline in `.github/workflows/publish-images.yml` and reviewed digest/config capture in `production/release-manifest.example`. Include least-privilege registry permissions, target platform, compatible predecessor, and explicit failure reporting (FR-015).
- [ ] T033 [US4] Verify required checks and artifact secret scanning, then run the gated promotion and deliberate health-failure rollback rehearsal using `production/README.md`. Record versioned artifacts, job results, and rollback observations in `specs/006-production-portfolio-release/evidence/ci-release.md` after T022, T030–T032 and T049 (FR-014, FR-015, SC-003).

## Phase 7 — US5 Recover accepted delivery work after interruption (P1)

**Independent test** — Interrupt each durable handoff with ten synthetic events. Compare IDs, due times, attempts and receiver observations after dependencies recover.

- [X] T034 [P] [US5] Add stubbed tests for committed-but-unenqueued work, lost notifications, retry booking, stale claims, repeated failure/timeout, duplicate jobs, and unknown outcomes in `backend/spec/services/deliveries/production_recovery_spec.rb` (FR-016, FR-017).
- [X] T035 [US5] Fix gaps found by T034 in `backend/app/services/deliveries/sweeper.rb`, `backend/app/services/deliveries/recovery.rb`, and `backend/app/jobs/delivery_job.rb`. Apply [data-model.md](data-model.md#canonical-field-identifiers) constraints for `Delivery.id`, `Delivery.work_generation`, `Delivery.work_due_at`, `Delivery.policy_snapshot`, `DeliveryAttempt.id`, `DeliveryAttempt.attempt_number`, `DeliveryAttempt.started_at`, `DeliveryAttempt.completed_at`, `DeliveryReplayItem.id`, `DeliveryReplayItem.confirmation_id`, `DeliveryReplayItem.expected_failure_generation`, and `DeliveryReplayItem.expected_endpoint_revision`. Preserve database-first admission and stable at-least-once semantics (FR-016).
- [ ] T036 [US5] Execute the disposable restart, crash, dependency recovery and backlog drills with the bounded isolated receiver as specified in `specs/006-production-portfolio-release/quickstart.md`. Record observations in `specs/006-production-portfolio-release/evidence/delivery-recovery.md` after T030, T035 and the production receipt path in T046 (FR-017, SC-004).

## Phase 8 — US6 Identify and diagnose operational failures (P1)

**Independent test** — Inject API, worker, database, queue, failed-delivery and low-storage faults. Use private signals and logs to identify each cause and trace one delivery within 15 minutes.

- [X] T037 [P] [US6] Add private telemetry, scope and redaction tests, including 403 for an ordinary operator with a valid private session and denial on the next request after maintainer grant revocation, in `backend/spec/requests/api/v1/operational_health_spec.rb` and `backend/spec/services/deliveries/operational_correlation_spec.rb` (FR-018, FR-019).
- [X] T038 [US6] Add structured request and dispatch correlation, maintainer-only worker/queue/database diagnostic details, a current grant check on each detailed readiness request, redacted outcome measures and bounded logs in `backend/config/initializers/operational_logging.rb`, `backend/app/services/deliveries/operational_status.rb`, and `backend/app/controllers/api/v1/readiness_controller.rb` after T023. Apply [data-model.md](data-model.md#canonical-field-identifiers) fields `OperationalObservation.correlation_record`, `OperationalObservation.health_signal`, and `OperationalObservation.retention_window` (FR-018, FR-019).
- [X] T039 [P] [US6] Add project-scoped CPU, memory, disk, persistent-volume, queue-age, and backup freshness inspection to `production/bin/diagnose`, with suggested thresholds and first responses in `production/troubleshooting.md` (FR-018, FR-019).
- [ ] T040 [US6] Run the fault diagnosis/trace walkthrough and record timings, minimal probe output, maintainer access, and ordinary operator denial in `specs/006-production-portfolio-release/evidence/observability.md` after T028, T029, T038 and T039 (SC-005).

## Phase 9 — US7 Keep storage bounded and restore data (P1)

**Independent test** — Expire aged synthetic records, retry equivalent and conflicting publishes around both cutoffs, and restore a protected backup into an isolated project with egress paused.

- [X] T041 [P] [US7] Write receipt and cleanup specs in `backend/spec/services/events/publish_retention_spec.rb` and `backend/spec/services/retention/cleanup_spec.rb` for JSON equivalence, same-key conflicts, tenant scope, cutoff boundaries, fresh reuse after expiry while protected work still exists, expired-session cleanup that preserves current sessions, and concurrent cleanup/replay (FR-020, SC-006).
- [X] T042 [P] [US7] Draft the backup/restore contract test in `production/bin/check-recovery` for isolated target validation, corruption and missing-key refusal, egress pause, key custody, provenance, and timed restored integrity (FR-021, SC-006).
- [X] T043 [US7] Add receipt and event-expiry schema and invariants in `backend/db/migrate/`, `backend/app/models/publish_receipt.rb`, and `backend/app/models/event.rb` under serialized migration ownership. Implement [data-model.md](data-model.md#canonical-field-identifiers) fields `PublishReceipt.application_id`, `PublishReceipt.idempotency_key`, `PublishReceipt.event_id`, `PublishReceipt.accepted_at`, `PublishReceipt.expires_at`, `PublishReceipt.canonical_digest`, `PublishReceipt.key_version`, `PublishReceipt.algorithm_version`, `PublishReceipt.response_metadata`, `Event.id`, `Event.application_id`, `Event.payload_expired_at`, `Event.event_type`, and `Event.payload` (FR-020).
- [X] T044 [US7] Add transactional dual-write and canonical fingerprinting in `backend/app/services/events/publisher.rb` and `backend/app/services/events/publish_fingerprint.rb` after T017 and T043. Preserve existing request equivalence and key scope, with protected key versions and parity fixtures (FR-003, FR-016, FR-020).
- [X] T045 [US7] Backfill and verify unexpired receipts using `backend/lib/tasks/publish_receipts.rake` and `backend/spec/tasks/publish_receipts_spec.rb`. Verify populated migration, bounded restartability, timestamp preservation and parity before cutover or destructive pruning (FR-010, FR-020).
- [X] T046 [US7] Enable receipt lookup after parity validation. Return original event ID and compatible publish response after payload expiration and handle expired reads/replay eligibility through compatible fields or new versions in `backend/app/services/events/publisher.rb`, `backend/app/controllers/concerns/publishes_events.rb`, and `backend/app/services/deliveries/replay_eligibility.rb`. After verifying populated migration and that no active publisher or compatible rollback image depends on the legacy event-key guard, retire it in a dedicated `backend/db/migrate/` migration. Exercise pre-expiry equivalence and conflicts, and verify a new receipt and fan-out at expiry while older protected work retains its original identity (FR-010, FR-020, SC-006).
- [X] T047 [US7] Implement configurable bounded scheduled purge in `backend/app/services/retention/cleanup.rb` and `backend/app/jobs/retention_cleanup_job.rb` after T045–T046. Sweep expired operator sessions in bounded, indexed batches while preserving active sessions and historical audit attribution. Preserve protected delivery work and receipt dependencies, and report data availability/retention effects in `frontend/src/features/events/event-detail-sheet.tsx` and `production/README.md` (FR-020).
- [X] T048 [US7] Implement daily and pre-release encrypted backup, off-host upload, verification and isolated restore commands in `production/bin/backup`, `production/bin/restore`, and `production/systemd/hookrelay-backup.timer` after T042. Apply [data-model.md](data-model.md#canonical-field-identifiers) fields `BackupManifest.object_id`, `BackupManifest.checksum`, `BackupManifest.snapshot_at`, `BackupManifest.schema_version`, `BackupManifest.artifact_ids`, `BackupManifest.object_size`, `BackupManifest.recovery_key_ids`, `BackupManifest.upload_verified_at`, and `BackupManifest.restore_verified_at`. Document writer/restore separation, session invalidation, reconciliation and deliberate resumption in `production/backup-and-restore.md` (FR-021).
- [X] T049 [US7] Run cutoff, interrupted cleanup and timed recovery rehearsals on the scoped stack after T028 and T043–T048. Record snapshot loss, elapsed time, DB/ownership/key integrity, no-egress evidence, and off-host status in `specs/006-production-portfolio-release/evidence/retention-recovery.md`. Use an independent backup failure domain to pass the off-host restore criterion. If unavailable, record same-host rehearsal results and leave that criterion pending (FR-020, FR-021, SC-006).

## Phase 10 — US8 Explore a safe public demo (P1)

**Independent test** — Use two anonymous browsers to publish fixtures, inspect a simulated failure, watch retry/recovery, replay, and reset. Confirm zero production mutations, sends or cross-session leakage.

**Prerequisite** — Run the local Phase 7A checkpoint T069 before implementing the production demo. A pending independent-failure-domain restore leaves full 7A qualification open and permits local demo preparation. The independent test can run with its synthetic fixtures and static artifact.

- [X] T050 [P] [US8] Write deterministic simulator/reset tests in `frontend/src/lib/mock-engine/portfolio-simulator.test.ts` and synthetic journey/isolation tests in `frontend/e2e/public-demo.spec.ts`. Cover deep links, HTTP scenarios, retry/replay history, usage limits, unavailable storage and zero live network actions (FR-022, FR-023, SC-007).
- [X] T051 [US8] Implement fixture-backed simulation and storage in `frontend/src/lib/mock-engine/portfolio-simulator.ts` and `frontend/src/lib/mock-engine/storage.ts`. Apply [data-model.md](data-model.md#canonical-field-identifiers) fields `DemoSession.seed_version`, `DemoSession.clock`, `DemoSession.outcomes`, `DemoSession.mutation_counts`, `DemoSession.expires_at`, and `DemoSession.reset_generation` (FR-022, FR-023).
- [X] T052 [US8] Reuse the dashboard routes/components at the demo entry in `frontend/src/routes/demo-router.tsx` and add the visible simulation label, scenario picker, synthetic payload detail, stats and reset in `frontend/src/features/demo/demo-controls.tsx`. Leave real auth/credential tools and arbitrary destinations out of the demo entry (FR-022, FR-023).
- [ ] T053 [US8] Verify the artifact under the demo Caddy policy from T029 and check that live-only adapters and configuration are absent. Run the two-context test and record the five-participant walkthrough, timings, failures and observations in `specs/006-production-portfolio-release/evidence/demo.md` against SC-007. Leave any unobserved participant evidence open (FR-023, SC-007).

## Phase 11 — US9 Select and prepare affordable HTTPS hosting (P1)

**Independent test** — Compare official allowances and at least one fallback to the measured rehearsal envelope, then walk the host setup without touching cloud resources.

- [X] T054 [P] [US9] Verify current official OCI A1 home-region eligibility, quotas, reclamation, storage, egress, public IP, registry, backup retention, DNS/TLS and fallback pricing. Record an itemized monthly estimate with a date and account-specific unknowns in `production/hosting.md` (FR-024, SC-009).
- [ ] T055 [US9] Compare ARM64 boot, measured CPU/memory/disk, backup, and throughput evidence from T030, T049 and T064 to the candidate and fallback. Record an eligibility decision, unverified capacity and actual cost gates in `production/hosting.md` (FR-024, SC-008).
- [X] T056 [US9] Finalize the host and private-access prerequisites, DNS/ACME, off-host storage, required secret/permission references, and exact manual steps in `production/README.md` and `production/hosting.md`. Walk the guide from a clean rehearsal setup without provisioning or changing a cloud resource (FR-024, SC-009).

## Phase 12 — US10 Explain the product and engineering decisions (P1)

**Independent test** — From a clean checkout, follow setup and both example formats against a controlled receiver, and compare public claims to recorded evidence.

- [X] T057 [P] [US10] Write ADRs in `docs/decisions/0001-platform-and-persistence.md`, `docs/decisions/0002-delivery-and-recovery.md`, `docs/decisions/0003-webhook-security.md`, and `docs/decisions/0004-production-access-and-deployment.md`. Include rationale, alternatives and consequences for the monolith, persistence, Sidekiq, durable dispatch, delivery semantics, signing, egress, operator access, demo, and deployment topology (FR-026).
- [X] T058 [US10] Document implemented versioned routes, private registration/session/CSRF, bearer publishing, signing, retries/replays, idempotency and expiry, and scoped error behavior in `docs/api.md`. Add runnable cURL and Ruby examples in `examples/webhook-integration.sh` and `examples/webhook_receiver.rb` using disposable credentials and an isolated receiver (FR-025, SC-009).
- [X] T059 [US10] Update `README.md` with product overview, verified implemented features, architecture and delivery flow, stack, local/Docker setup, tests, deployment, security, demo and limitations. Capture synthetic screenshots in `docs/screenshots/dashboard.png` and `docs/screenshots/delivery-detail.png` after T053 (FR-025, SC-007).
- [ ] T060 [US10] Run both documented integration example formats, README setup and the demo tour from a clean rehearsal checkout. Compare outputs to actual contracts and record observations in `specs/006-production-portfolio-release/evidence/documentation.md` (SC-009).

## Phase 13 — US11 Verify capacity and user-facing performance (P1)

**Independent test** — Use an isolated controlled receiver and candidate resource caps to run steady, burst, near-limit payload and deep-history profiles. Record actual results and bottlenecks.

- [X] T061 [P] [US11] Build a reproducible local benchmark driver in `production/bin/benchmark` and synthetic seed task in `backend/lib/tasks/production_benchmark.rake` using the existing monitoring fixture patterns. Refuse non-rehearsal targets and real external receiver traffic (FR-027).
- [ ] T062 [US11] Run the [rehearsal workload](quickstart.md#5-measure-capacity-and-diagnose-faults) after T030, T036, T039, T046 and T061. Record achieved load, latency percentiles, queue timing, concurrent sends, memory/CPU/disk/connection usage, near-limit results and backup headroom in `specs/006-production-portfolio-release/evidence/performance.md` (FR-027, SC-008).
- [X] T063 [US11] Review query plans and indexes for history, dispatch and retention in `backend/db/structure.sql`, `backend/app/services/deliveries/metrics_query.rb` and `backend/app/services/retention/cleanup.rb`. Apply only benchmark-backed fixes with safe migrations in `backend/db/migrate/`, and justify the measured quota and disk budget in `production/README.md` (FR-007, FR-010, FR-027).
- [ ] T064 [US11] Repeat the controlled workload after any fixes, preserving setup and comparison results in `specs/006-production-portfolio-release/evidence/performance.md`. Record misses, approved constraints or blockers, and the supported capacity envelope (FR-027, SC-008).

## Phase 14 — US12 Verify and authorize release (P1)

**Independent test** — Verify promotion fails with missing evidence. Run local release checks for the exact candidate. Validate a live candidate separately when the owner has authorized access.

- [X] T065 [P] [US12] Define the release checklist and machine-readable evidence example in `production/release-checklist.md` and `production/release-evidence.example.json`. Apply [data-model.md](data-model.md#canonical-field-identifiers) fields `ReleaseRecord.source_revision`, `ReleaseRecord.image_digests`, `ReleaseRecord.config_hash`, `ReleaseRecord.gate_observations`, `ReleaseRecord.owner`, `ReleaseRecord.observed_at`, `ReleaseRecord.schema_version`, `ReleaseRecord.backup_reference`, `ReleaseRecord.evidence_paths`, and `ReleaseRecord.decision` (FR-028).
- [X] T066 [US12] Implement a read-only gate checker and test missing/failing evidence in `production/bin/check-release` and `production/bin/check-release-test` after T065. Fail closed on blockers and stale or mismatched artifact evidence. Keep phase 7A, candidate demo and live observations independently reportable (FR-028).
- [ ] T067 [US12] Run full local suites and static/dependency scans for the final 7A candidate. Reconcile security dispositions, qualification build, lifecycle tests, ingress, telemetry, and operated migration/rollback in `specs/006-production-portfolio-release/evidence/release-local.md` after US1–US7 and T064 (FR-008, FR-014, FR-028, SC-002, SC-003).
- [ ] T068 [US12] Rehearse the manual release and retraction commands using only the scoped local candidate and verify prior-release, unavailable-prior and incompatible-schema paths. Record backup/restore and candidate identities in `specs/006-production-portfolio-release/evidence/release-local.md` after T022 and T066–T067 (FR-015, FR-021, FR-028).
- [ ] T069 [US12] Apply the 7A checkpoint from `production/release-checklist.md` to `specs/006-production-portfolio-release/evidence/release-local.md`. Close locally testable gates before starting US8. Record unavailable independent-failure-domain restore evidence as pending for full Phase 7A qualification. Allow local preparation while keeping public promotion gated (FR-028).
- [ ] T070 [US12] Complete the local 7B candidate rehearsal and reconfirm the 7A gate on the candidate digests after T053, T056 and T060. Record readiness to request owner review or the specific blockers for cloud access, eligibility, costs, required DNS, backups or the authorized receiver in `specs/006-production-portfolio-release/evidence/release-candidate.md` (FR-024, FR-028).
- [ ] T071 [US12] **Owner-authorized live step.** After T070 and explicit separate approval, the authorized operator follows `production/README.md` on the approved host with public traffic gated. Verify eligibility and cost, public certificate setup, private access, production health, private DB/queue ports, off-host backup/restore and live rollback. Close any pending independent-failure-domain restore criterion before marking Phase 7A passed, and send one authorized synthetic signed webhook to the approved HTTPS receiver. Record the exact observed evidence in `specs/006-production-portfolio-release/evidence/release-live.md` (FR-024, FR-028, SC-010).
- [ ] T072 [US12] **Owner-authorized live step.** After T071, full Phase 7A evidence, and launch approval, the operator opens the reviewed route configuration using `production/README.md`. From outside, verify anonymous HTTPS and the demo, publishing and invalid-key refusal, and private management denial. Retract on failed verification and record the result in `specs/006-production-portfolio-release/evidence/release-live.md` (FR-028, SC-010).

## Phase 15 — Polish and cross-cutting concerns

- [X] T073 Check changed files for conflicts with existing local tooling, project conventions, tracked secret material and stale docs in `README.md`, `AGENTS.md`, and `production/README.md`. Keep application claims aligned with observed results (FR-008, FR-025, FR-028).
- [X] T074 Verify final traceability and update the validation guide with actual local commands and evidence links in `specs/006-production-portfolio-release/quickstart.md` and `specs/006-production-portfolio-release/evidence/README.md`. Complete the local handoff with any live tasks still pending authorized action (FR-028).

## Implementation handoff

Checked items have implementation or verification evidence in the [local handoff](evidence/release-local.md). Two capped historical reporting runs passed, with an earlier timeout retained in the evidence. Open integrated checks include the broader host fault matrix, peak resource qualification, participant walkthrough, and the hosted immutable candidate. Live work remains separately gated on owner approval, independent restore and target-environment observations.

## Dependencies and execution order

- T001–T003 → T004–T006 → story work. Each story's tests and feature code can be exercised on its own fixtures. Execute its integrated verification after the necessary shared stack and services exist.
- US1 and US2 establish authorization and runtime settings. US3 packaging drafts T026–T027 can start from the foundation. US3 integration T028–T030 follows runtime settings and compatible app artifacts. Use a synthetic-only static test fixture before US8.
- US4 needs US3 for image and integration verification. US5 service tests/code can proceed independently of packaging, with T036 waiting for the live-shaped local stack and T046. US6 diagnostics follows readiness. US7 uses the US1 quota path, the US5 delivery state, and the US3 stack. Run the integrated US2 and US4 rollback rehearsals after T022 and T049. T022 provides the local release runbook for T033 and T068. T056 completes its hosting-specific instructions.
- US11 measures the integrated 7A build. Its T064 feeds US9's selection and US12's local checkpoint. The local checkpoint in US12 runs before US8. A pending independent restore does not prevent local 7B preparation. It does prevent full Phase 7A qualification and public promotion. US9 desk research and US10 ADR drafting can overlap 7A where they need no results yet. Final public docs follow the verified demo and hosting evidence. T070 retests the 7A boundary against the final 7B artifact before anyone requests live access.
- T071 and T072 stay gated on explicit owner authorization, actual access and evidence. Finish T073–T074 locally as part of the release handoff, independently of whether live authorization is available. Cloud provisioning, production changes and production workflow activation are outside the local task sequence.

### Parallel work examples by story

| Story | Parallel work with separate paths |
| --- | --- |
| US1 | T007 private sessions, T008 authorization, T009 sender safety, T010 quotas, and T011 browser tests. |
| US2 | T020 failure fixtures, T021 API configuration, and T022 worker configuration. |
| US3 | T026 scope/ingress checks and T027 image packaging. |
| US4 | T032 publish-only definition alongside T031 PR integration, after each one's prerequisites. |
| US5 | T034 recovery tests alongside US6 signal tests and US7 retention fixtures. Keep shared delivery edits serialized. |
| US6 | T037 telemetry test coverage and T039 host-side diagnostic scripts. |
| US7 | T041 expiry tests and T042 backup contract tests. The backup lane can proceed independently of receipt migrations after its own prerequisites. |
| US8 | T050 browser and simulator test drafting after T069, and hosting or ADR work in other lanes. |
| US9 | T054 desk review alongside local performance execution. |
| US10 | T057 ADRs alongside the frontend and deployment work, with final evidence verified later. |
| US11 | T061 benchmark tooling alongside recovery rehearsals before benchmark execution. |
| US12 | T065 evidence schema/checklist alongside benchmark preparation and artifact assembly. |

## Implementation strategy

1. Start with the local security MVP, US1 plus setup/foundation. Prove authorization, credential handling, route privacy and send safety before integrating additional functionality. It is a validation milestone.
2. Delegate disjoint implementation paths to agents using the same or a lower model. Agent A owns authorization and egress, Agent B owns quotas/receipts/retention and durable recovery, and Agent C owns production packaging/CI. The root owns contract changes, serial merge/migration order, integrated verification and evidence. Reuse an available agent for the demo once Phase 7A passes.
3. Finish US2–US7 and the US11 benchmark; complete the local US12 checkpoint. Add US8–US10 deliverables and requalify the exact 7B candidate. Use the manual live gate when authorized and preserve local accomplishments if cloud access is unavailable.
