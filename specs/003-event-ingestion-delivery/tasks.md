---

description: "Task list for Event Ingestion & Asynchronous Webhook Delivery"
---

# Tasks: Event Ingestion & Asynchronous Webhook Delivery

**Input**: Design documents from `/specs/003-event-ingestion-delivery/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/, quickstart.md (all present)

**Tests**: Included — spec FR-057 explicitly requires automated test coverage, and the constitution (Principle IX) mandates it.

**Organization**: Tasks are grouped by user story. All nine stories in spec.md are Priority P1, so phases below are sequenced by genuine build dependency (explained in Dependencies & Execution Order), not spec's listed order — each task still carries its own spec-accurate `[US#]` label.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: Which spec.md user story this task belongs to (US1, US2, US3, US4, US5, US6, US7, US8, US9)
- Every task names its exact file path(s)

## Path Conventions

Web application layout (plan.md): `backend/` (Rails API + Sidekiq), `frontend/` (React SPA), `dev-webhook-receiver/` (standalone Ruby app), plus `compose.yaml` / `.env.example` at the repo root.

---

## Phase 1: Setup

**Purpose**: Nothing feature-specific yet — just confirm the environment this feature needs is ready.

- [X] T001 Confirm `faraday`, `bcrypt`, `sidekiq`, `redis`, `webmock` are already present in `backend/Gemfile` (research.md §4, §6, §7 — no new backend gem is added by this feature); no action needed if present, otherwise stop and flag the mismatch before continuing
- [X] T002 [P] Create `dev-webhook-receiver/Gemfile` pinning only `gem "webrick"` (confirmed removed from Ruby 3.0+ stdlib, research.md §10) and run `bundle lock` to generate `dev-webhook-receiver/Gemfile.lock`
- [X] T003 [P] Create `dev-webhook-receiver/Dockerfile` (same Ruby version as `backend/.ruby-version`, `bundle install`, `CMD ["ruby", "receiver.rb"]`)
- [X] T004 Run `cd backend && bin/rails db:encryption:init` and add the generated `active_record_encryption:` keys to `backend/config/credentials.yml.enc` for the development environment (research.md §4); confirm `backend/config/master.key` stays `.gitignore`d (already confirmed: matches `/config/*.key` in `backend/.gitignore`)

**Checkpoint**: Dependencies confirmed, dev receiver's own tiny project scaffolded, development AR Encryption keys exist.

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Shared schema and infrastructure every user story below depends on. No user story's tasks can start until this phase is done.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

- [X] T005 Create migration `backend/db/migrate/..._create_events.rb`: `id` uuid PK default `gen_random_uuid()`; `application_id` uuid NOT NULL (FK → `applications`, indexed); `event_type` string NOT NULL; `payload` jsonb NOT NULL; `idempotency_key` string nullable; `created_at` datetime NOT NULL (no `updated_at` — data-model.md: "an `Event` is immutable once created"); indexes `index_events_on_application_id`, a partial unique index `index_events_on_application_id_and_idempotency_key` `unique: true, where: "idempotency_key IS NOT NULL"`, and `index_events_on_application_id_and_created_at`
- [X] T006 Create migration `backend/db/migrate/..._create_deliveries.rb`: `id` uuid PK; `event_id` uuid NOT NULL (FK → `events`, indexed); `webhook_endpoint_id` uuid NOT NULL (FK → `webhook_endpoints`, indexed); `application_id` uuid NOT NULL (FK → `applications`, indexed — denormalized per data-model.md so no query needs to join through `events`); `status` string NOT NULL default `"pending"`; `destination_url` string NOT NULL; `attempts_count` integer NOT NULL default `0`; `current_attempt_id` uuid nullable with **no foreign-key constraint** (data-model.md: the real integrity guarantee is `delivery_attempts`'s own unique index, not a FK here); `last_attempt_started_at` datetime nullable; `last_enqueued_at` datetime nullable; `created_at`/`updated_at` NOT NULL; a unique index `index_deliveries_on_event_id_and_webhook_endpoint_id`; `index_deliveries_on_application_id_and_created_at`; `index_deliveries_on_status_and_last_attempt_started_at`
- [X] T007 Create migration `backend/db/migrate/..._create_delivery_attempts.rb`: `id` uuid PK; `delivery_id` uuid NOT NULL (FK → `deliveries`, indexed); `attempt_number` integer NOT NULL; `destination_url` string NOT NULL; `outcome` string nullable; `http_status` integer nullable; `duration_ms` integer nullable; `error_category` string nullable; `response_excerpt` text nullable; `started_at` datetime NOT NULL; `completed_at` datetime nullable; a unique index `index_delivery_attempts_on_delivery_id_and_attempt_number`
- [X] T008 Create migration `backend/db/migrate/..._create_application_api_keys.rb`: `id` uuid PK; `application_id` uuid NOT NULL (FK → `applications`, indexed); `label` string NOT NULL; `lookup_id` string NOT NULL with a unique index; `key_salt` string NOT NULL; `key_digest` string NOT NULL; `display_prefix` string NOT NULL; `revoked_at` datetime nullable; `created_at` datetime NOT NULL
- [X] T009 Create migration `backend/db/migrate/..._add_signing_secret_ciphertext_to_webhook_endpoints.rb`: adds `signing_secret_ciphertext` text, nullable, to `webhook_endpoints` (data-model.md: "`NULL` for every endpoint created before this feature shipped")
- [X] T010 Run `cd backend && bin/rails db:migrate` and confirm `backend/db/structure.sql` picks up all five changes from T005–T009
- [X] T011 [P] Add literal, fixed Active Record Encryption keys to `backend/config/environments/test.rb` (research.md §4 — exact code: `config.active_record.encryption.primary_key = "test" * 8`, `.deterministic_key = "test" * 8`, `.key_derivation_salt = "test" * 8`)
- [X] T012 [P] Add `:key_digest` to the filtered-parameter list in `backend/config/initializers/filter_parameter_logging.rb` (research.md §9 — `:secret`, `:_key`, `:salt`, `:token` already partial-match `signing_secret`, `signing_secret_ciphertext`, `key_salt`, and `idempotency_key`; `key_digest` is the one new field not already covered)
- [X] T013 [P] Add `:application` to `backend/app/models/current.rb`'s `ActiveSupport::CurrentAttributes` list
- [X] T014 [P] Add `has_many :events, dependent: :restrict_with_exception` and `has_many :application_api_keys, dependent: :destroy` to `backend/app/models/application.rb`
- [X] T015 [P] Extract the shared CIDR denylist and scheme/host safety checks (research.md §7 — covers `0.0.0.0/8`, `127.0.0.0/8`, `::1/128`, `10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`, `100.64.0.0/10`, `169.254.0.0/16`, `fe80::/10`, `169.254.169.254/32`, `224.0.0.0/4`, `ff00::/8`, `192.0.2.0/24`, `198.51.100.0/24`, `203.0.113.0/24`, `240.0.0.0/4`, `fc00::/7`, after normalizing IPv4-mapped IPv6) into a new `backend/app/lib/destination_safety.rb` module
- [X] T016 Refactor `backend/app/validators/safe_destination_url_validator.rb` (MODIFIED) to delegate its IP-range logic to `DestinationSafety` (T015) instead of its own private methods, preserving its existing registration-time behavior exactly (confirm `backend/spec/models/webhook_endpoint_spec.rb`'s existing destination-URL tests still pass unchanged)
- [X] T017 [P] Add a `direction: :desc` option to `backend/app/controllers/concerns/cursor_paginatable.rb`'s `paginate_cursor`/`apply_cursor` (Events and Deliveries lists need newest-first; every existing caller keeps today's ascending default unchanged)
- [X] T018 [P] Add `DEV_WEBHOOK_RECEIVER_HOSTS=` (commented, development-only) to `.env.example` (research.md §10)
- [X] T019 Add the `dev-webhook-receiver` service to `compose.yaml`: `profiles: [dev]`, `ports: ["4567:4567"]`, no `depends_on` the main stack; give the `sidekiq` service an explicit concurrency flag (`command: ["bundle", "exec", "sidekiq", "-c", "5"]`) and set its own `RAILS_MAX_THREADS: "6"` env var (research.md §3 — concurrency and pool size must be decoupled, since Sidekiq otherwise defaults concurrency from the same `RAILS_MAX_THREADS` `database.yml` reads for pool size)

**Checkpoint**: Schema exists for all four new tables plus the `webhook_endpoints` extension; shared safety/logging/pagination/encryption infrastructure is in place. User story work can now begin.

---

## Phase 3: User Story 9 - Issue and manage application API keys (Priority: P1)

**Goal**: An application owner can create, list, and revoke application-scoped API keys from the dashboard, each shown in full exactly once.

**Independent Test** (spec.md): Create a key for an application, confirm its plaintext value appears only in the creation response, publish an event with it (US1), then revoke it and confirm it no longer authenticates any further publish request.

**Why this phase runs first despite being spec's User Story 9**: every other story's "publish an event" step needs a credential — this is the actual prerequisite, not a convenience reordering.

### Tests for User Story 9

- [X] T020 [P] [US9] Model spec `backend/spec/models/application_api_key_spec.rb`: key generation produces a distinct `lookup_id`, `key_salt`, and `key_digest`; `label` validation (present, 1–100 chars, data-model.md); verifying the correct plaintext secret against `key_salt`/`key_digest` succeeds, a wrong secret fails, using `ActiveSupport::SecurityUtils.secure_compare`
- [X] T021 [P] [US9] Request spec `backend/spec/requests/api/v1/application_api_keys_spec.rb`: `POST` creates a key and returns `api_key` (plaintext) only in that response (FR-050); `GET` list never includes `api_key`, shows `label`/`display_prefix`/`revoked_at`/`created_at` (FR-052); `DELETE` revokes, and revoking twice returns the same state rather than an error (FR-052); all three reject a different workspace's `application_id` as not-found (FR-053); an application may hold two simultaneously active keys (FR-051)
- [X] T022 [P] [US9] Factory `backend/spec/factories/application_api_keys.rb` exposing the generated plaintext secret via a transient attribute for use by other stories' specs (US1, US4, US8 all need a real, usable key in their own specs)

### Implementation for User Story 9

- [X] T023 [US9] Create `backend/app/models/application_api_key.rb`: `belongs_to :application`; `.generate_for(application, label:)` class method producing `lookup_id` (12-char random base36, collision-retried per data-model.md), `key_salt` (`SecureRandom.hex(16)`), `key_digest` (`SHA256(key_salt + secret)`), `display_prefix` (e.g. `"hr_live_" + lookup_id.first(8)`), and returning the plaintext token (`"hr_live_#{lookup_id}#{secret}"`) alongside the persisted record; `.authenticate(token)` class method parsing the token, looking up by `lookup_id`, rejecting if `revoked_at` present, and comparing digests with `ActiveSupport::SecurityUtils.secure_compare`; `#revoke!` sets `revoked_at` once, no-ops if already set
- [X] T024 [US9] Create `backend/app/controllers/concerns/authenticates_application_api_key.rb` (mirrors `authenticates_workspace.rb`): reads `Authorization: Bearer <token>`, calls `ApplicationApiKey.authenticate`, sets `Current.application` on success, renders the uniform `401 unauthenticated` (FR-003 — identical response whether missing, malformed, unknown, or revoked) otherwise
- [X] T025 [US9] Create `backend/app/controllers/api/v1/application_api_keys_controller.rb` (`include AuthenticatesWorkspace`): `create` (finds `application` via `Current.workspace.applications.find`, builds and saves a key, renders the creation shape with `api_key`); `index` (lists all of an application's keys, revoked included, newest-first, standard shape without `api_key`); `destroy` (revokes, returns standard shape, 200 either way per FR-052)
- [X] T026 [US9] Add nested routes in `backend/config/routes.rb`: `resources :applications do resources :api_keys, only: %i[create index destroy], controller: "application_api_keys" end`
- [X] T027 [US9] Create `frontend/src/lib/api/application-api-keys.ts`: `createApiKey`, `listApiKeys`, `revokeApiKey` functions against `contracts/application-api-keys-api.md`'s shapes
- [X] T028 [US9] Create `frontend/src/features/api-keys/queries.ts` and `schemas.ts` (TanStack Query hooks + Zod schema, mirroring `frontend/src/features/applications/queries.ts`'s pattern)
- [X] T029 [US9] Update `frontend/src/features/api-keys/api-keys-page.tsx` and `frontend/src/features/api-keys/create-api-key-dialog.tsx` (MODIFIED) to read/write through T027–T028 instead of the mock engine; the creation dialog shows the plaintext key exactly once with a copy affordance and an explicit "you won't see this again" notice

**Checkpoint**: An application owner can create, list, and revoke real API keys end to end; the (previously mock) API Keys page is fully wired.

---

## Phase 4: User Story 1 - Publish an event through the API (Priority: P1) 🎯 MVP

**Goal**: An application developer can publish an event, authenticated by an application API key, and get it durably accepted.

**Independent Test** (spec.md): Send a valid publish request with a valid credential and confirm a unique event is created, persisted, and returned with an acceptance response — independent of subscription matching, dispatch, or delivery.

### Tests for User Story 1

- [X] T030 [P] [US1] Service spec `backend/spec/services/events/publisher_spec.rb`: accepts valid input and persists an `Event`; rejects an event type not in `EventType::CATALOG` or not in the application's `supported_event_types` (FR-005); rejects a non-object `data`/missing `data` (FR-006); rejects publication for an archived application (FR-004); same idempotency key + same type/payload returns the original event, creates nothing new (FR-009); same idempotency key + different type or payload raises a conflict (FR-010); two different applications may reuse the same idempotency key value independently (FR-008); a concurrent double-submit of the same idempotency key (two threads/processes racing the same `INSERT`) still yields exactly one `Event` and no raised error to either caller (research.md §5's `requires_new: true` savepoint); a publish whose subsequent `DeliveryJob.perform_async` call is stubbed to raise (simulating Redis unreachable) still returns `202` to the client, with the delivery row left `pending` (FR-017)
- [X] T031 [P] [US1] Request spec `backend/spec/requests/api/v1/event_ingestion_spec.rb`: `POST /api/v1/events` with a valid `Authorization: Bearer` header succeeds (`202`); missing/malformed/unknown/revoked key all return the identical `401` shape (FR-003); a request over the 256KB size limit (research.md §11) returns `413` before any JSON parsing; an unsupported `type` or non-object `data` returns `422` (contracts/events-api.md); a repeated `Idempotency-Key` with a different body returns `409`
- [X] T032 [P] [US1] Model spec `backend/spec/models/event_spec.rb`: `application_id`, `event_type`, `payload` required; immutability (no `updated_at`); the partial unique index on `(application_id, idempotency_key)` from T005

### Implementation for User Story 1

- [X] T033 [US1] Create `backend/app/models/event.rb`: `belongs_to :application`; `has_many :deliveries`; validates `event_type` present and `EventType.supported_by?(application, event_type)`; validates `payload` is a `Hash` (not array/scalar)
- [X] T034 [US1] Create `backend/app/services/events/publisher.rb`: validates the application is not archived (FR-004) and the event type/payload (FR-005–FR-006); wraps the `Event` insert in `ActiveRecord::Base.transaction(requires_new: true)` (research.md §5), rescuing `ActiveRecord::RecordNotUnique` to re-read the conflicting row and compare `event_type`/`payload` for a safe-replay (return existing) vs. conflict (`raise` a typed conflict error) outcome; on success, synchronously performs subscription matching and delivery-record creation (implemented fully in US2 — this task only wires the call site and the overall transaction boundary); after the transaction commits, iterates every newly created `Delivery` id and calls `DeliveryJob.perform_async(delivery.id)`, rescuing and logging (not raising) any enqueue failure per FR-017 — the delivery row stays `pending` and eligible for the sweeper either way, but the normal path does not wait on the sweeper's grace period
- [X] T035 [US1] Create `backend/app/controllers/api/v1/event_ingestion_controller.rb` (`include AuthenticatesApplicationApiKey`, deliberately **not** `AuthenticatesWorkspace`): enforces the 256KB request-size cap before parsing (research.md §11 — check `request.content_length`, reject `413` if absent-but-chunked-and-oversized via a size-capped body read); calls `Events::Publisher`, rendering `202`/`409`/`422` per `contracts/events-api.md`
- [X] T036 [US1] Add the ingestion route in `backend/config/routes.rb`: `post "events", to: "event_ingestion#create"` (NOT nested under `resources :events`)
- [X] T037 [US1] Create `backend/spec/factories/events.rb`

**Checkpoint**: An application can authenticate with a real API key and publish a real, durably persisted event. (Subscription matching/delivery creation lands in the next phase — until then, `Events::Publisher` creates no deliveries.)

---

## Phase 5: User Story 2 - Identify subscribed endpoints and create delivery records (Priority: P1)

**Goal**: Every accepted event deterministically produces exactly one delivery record per currently-eligible subscribed endpoint.

**Independent Test** (spec.md): Seed endpoints in various states against a single application, publish one event, confirm the resulting delivery-record set exactly matches eligible endpoints — independent of actual HTTP dispatch.

### Tests for User Story 2

- [X] T038 [P] [US2] Service spec addition in `backend/spec/services/events/publisher_spec.rb`: three active/enabled/subscribed endpoints plus one disabled and one subscribed-to-a-different-type → exactly three `Delivery` rows, one per eligible endpoint (FR-012); an endpoint belonging to a different application is never matched even with the same event-type subscription (FR-012); zero eligible endpoints still accepts and persists the event, creates no `Delivery`, and is not an error (FR-014); each created `Delivery`'s `destination_url` matches the endpoint's URL at that moment (FR-015)
- [X] T039 [P] [US2] Model spec `backend/spec/models/delivery_spec.rb`: the unique `(event_id, webhook_endpoint_id)` index (T006) rejects a duplicate at the DB level even when created directly, bypassing the service
- [X] T040 [P] [US2] Service spec: delivery-record creation is attempted twice for the same already-fanned-out event (simulating a retried step) and still produces at most one `Delivery` per `(event, endpoint)` pair (FR-013) via `insert_all(..., unique_by: ...)`
- [X] T041 [P] [US2] Service spec: an application is archived in the window between an event's acceptance and matching (the Edge Cases race) — matching re-checks current archived status and creates no delivery records for that event (spec Edge Case, equivalent to the zero-eligible-endpoints case)

### Implementation for User Story 2

- [X] T042 [US2] Create `backend/app/models/delivery.rb`: `belongs_to :event`, `belongs_to :webhook_endpoint`; `has_many :attempts, class_name: "DeliveryAttempt"`; status enum `pending`/`processing`/`delivered`/`failed` (string column, not a Rails native `enum` if that would fight the atomic `update_all` CAS pattern — plain string with a `STATUSES` constant is sufficient, consistent with `WebhookEndpoint`'s existing `status` pattern)
- [X] T043 [US2] Create `backend/app/models/delivery_attempt.rb`: `belongs_to :delivery`; `ERROR_CATEGORIES = %w[http_error redirect_not_followed timeout connection_failed dns_failure tls_error unsafe_destination secret_needs_rotation interrupted].freeze` (data-model.md)
- [X] T044 [US2] Implement subscription matching inside `backend/app/services/events/publisher.rb` (completing T034's stub): within the same transaction as the `Event` insert, select every `WebhookEndpoint` where `application_id = event.application_id AND status = "active" AND application is not archived AND event_subscriptions.event_type = event.event_type`, then `Delivery.insert_all(rows, unique_by: [:event_id, :webhook_endpoint_id])` with each row's `destination_url` snapshotted from the endpoint at that moment (FR-015) and `application_id` denormalized from the event
- [X] T045 [US2] Create `backend/spec/factories/deliveries.rb` and `backend/spec/factories/delivery_attempts.rb`

**Checkpoint**: Publishing an event now creates exactly the right set of delivery records — still with no outbound HTTP happening (that is US3/US4).

---

## Phase 6: User Story 5 - Sign outgoing webhook payloads (Priority: P1)

**Goal**: Every outbound delivery carries a documented, verifiable HMAC-SHA256 signature.

**Independent Test** (spec.md): Generate a signature for a known payload/secret/timestamp and confirm an independent verification routine accepts it, while a tampered payload, mismatched secret, or expired timestamp is rejected — independent of the network call itself.

### Tests for User Story 5

- [X] T046 [P] [US5] Service spec `backend/spec/services/deliveries/signer_spec.rb`: computes `HMAC-SHA256(secret, "#{timestamp}.#{raw_body}")` matching `contracts/webhook-delivery-contract.md`'s canonical string exactly; a one-byte change to the body changes the signature; the reference `verify_hookrelay_signature` (contracts/webhook-delivery-contract.md) run against this implementation's output returns `true` for a fresh timestamp and `false` for one older than 300 seconds
- [X] T047 [P] [US5] Model spec addition in `backend/spec/models/webhook_endpoint_spec.rb` (MODIFIED): both initial creation and `#rotate_secret!` populate `signing_secret_ciphertext` with a decryptable, non-nil value (FR-031); an endpoint with `signing_secret_ciphertext: nil` reports `#needs_secret_rotation? == true`

### Implementation for User Story 5

- [X] T048 [US5] Modify `backend/app/models/webhook_endpoint.rb`: add `encrypts :signing_secret_ciphertext` (Rails Active Record Encryption, non-deterministic); update `#generate_signing_secret` (creation) and `#rotate_secret!` to also write the freshly generated plaintext secret into `signing_secret_ciphertext`; add `#usable_signing_secret` (decrypts, `nil` if absent) and `#needs_secret_rotation?` (`signing_secret_ciphertext.nil?`)
- [X] T049 [US5] Create `backend/app/services/deliveries/signer.rb`: `.sign(secret:, timestamp:, raw_body:)` returning the hex HMAC-SHA256 per the canonical string in `contracts/webhook-delivery-contract.md`

**Checkpoint**: Signing logic is fully correct and independently testable — nothing sends it over HTTP yet.

---

## Phase 7: User Story 3 - Queue asynchronous webhook delivery durably (Priority: P1)

**Goal**: Delivery records are claimed, attempted, and recovered with the exact concurrency/durability guarantees in research.md §2–§3, §8 — using a stubbed HTTP call so this phase is testable before US4's real client exists.

**Independent Test** (spec.md): Publish events under normal conditions and under a simulated background-queue submission failure; confirm every persisted delivery record is eventually handed to a worker for processing, with the once-per-record guarantee — independent of what the worker does with it.

### Tests for User Story 3

- [X] T050 [P] [US3] Model spec addition in `backend/spec/models/delivery_spec.rb`: `#claim` transitions `pending` → `processing`, sets `current_attempt_id` to a new id, increments `attempts_count`, and creates exactly one `DeliveryAttempt` row with `attempt_number: 1`; calling `#claim` again on the same still-fresh `processing` row is a no-op (returns `nil`, no new attempt); `#claim` on a `processing`-and-stale row with `attempts_count: 1` succeeds, closes the dangling attempt as `outcome: "failed", error_category: "interrupted"`, and creates `attempt_number: 2`; `#claim` on a `processing`-and-stale row already at `attempts_count: 2` returns `nil` (never a third attempt)
- [X] T051 [P] [US3] Model spec: `#force_fail_if_exhausted` on a stale, `attempts_count: 2`, `processing` row sets `status: "failed"` and closes the open attempt as `interrupted`; on a row that doesn't match (already resolved, or not actually stale/exhausted) it is a no-op that touches nothing
- [X] T052 [P] [US3] Model spec: two simulated concurrent completions for the same delivery (one real outcome, one `force_fail_if_exhausted`) — only the first `UPDATE ... WHERE completed_at IS NULL` to run wins; the delivery's final status is never reversed out of a terminal state (FR-033) regardless of which one landed first
- [X] T053 [P] [US3] Service spec `backend/spec/services/deliveries/sweeper_spec.rb`: a `pending` delivery older than the grace period gets `DeliveryJob.perform_async` called for it exactly once per sweep even across repeated ticks within 60s (the `last_enqueued_at` CAS, research.md §3); a stale `processing` delivery with `attempts_count < 2` triggers another `DeliveryJob.perform_async`; a stale `processing` delivery already at `attempts_count == 2` calls `force_fail_if_exhausted` directly, with no job enqueued
- [X] T054 [P] [US3] Job spec `backend/spec/jobs/delivery_job_spec.rb` (stubbing `Deliveries::Dispatcher` to avoid any real HTTP call, which US4 will cover for real): `perform` is a no-op when `#claim` returns `nil`; `sidekiq_options retry: 0` is set; a raised exception inside `perform` is not silently swallowed (reaches Sidekiq's dead set under `retry: 0`)

### Implementation for User Story 3

- [X] T055 [US3] Implement `Delivery#claim` and `Delivery#force_fail_if_exhausted` in `backend/app/models/delivery.rb` exactly per the authoritative algorithm in research.md §2 (the guarded, transaction-wrapped `update_all` pair, with the dangling-attempt-close logic and the lock-ordering rule — Delivery row touched/locked before any `DeliveryAttempt` row in every transaction, to avoid the deadlock research.md §2 documents)
- [X] T056 [US3] Create `backend/app/jobs/delivery_job.rb`: `sidekiq_options retry: 0`; `perform(delivery_id)` calls `Deliveries::Dispatcher.new(delivery_id).call`, which internally calls `Delivery#claim` and no-ops if it returns `nil` (the actual HTTP attempt and outcome-recording are US4's responsibility — this task only wires the claim/no-op skeleton, with a placeholder/stubbed outcome-recording call that US4 replaces)
- [X] T057 [US3] Create `backend/app/services/deliveries/sweeper.rb`: `.start!`/`.stop!` class methods managing a single background `Thread` (one per Sidekiq server process) wrapped in `Rails.application.executor.wrap { ... }` each tick, polling every 15 seconds for (a) `pending` rows older than a 10s grace period, (b) stale (`last_attempt_started_at` older than the 30s threshold) `processing` rows with `attempts_count < 2`, and (c) stale `processing` rows already at `attempts_count == 2` — dispatching `DeliveryJob.perform_async` for (a)/(b) (gated by the `last_enqueued_at` CAS) and calling `Delivery#force_fail_if_exhausted` directly for (c)
- [X] T058 [US3] Modify `backend/config/initializers/sidekiq.rb`: `Sidekiq.configure_server { |c| c.on(:startup) { Deliveries::Sweeper.start! }; c.on(:shutdown) { Deliveries::Sweeper.stop! } }`

**Checkpoint**: The full claim/recover/bounded-attempt lifecycle is correct and tested, using whatever stub `Dispatcher` outcome-recording T056 left in place — US4 now replaces that stub with the real signed HTTP call.

---

## Phase 8: User Story 4 - Perform the outbound HTTP delivery (Priority: P1)

**Goal**: Each claimed delivery attempt performs one real, SSRF-safe, signed HTTP POST and records exactly what happened.

**Independent Test** (spec.md): With outbound HTTP calls mocked, process delivery records against destinations that return success, an error response, and a network failure/timeout; confirm each outcome is recorded accurately.

### Tests for User Story 4

- [X] T059 [P] [US4] Service spec `backend/spec/services/deliveries/safe_request_client_spec.rb` (stubs DNS resolution — never opens a real socket): a resolved address in each denylisted range from T015 is rejected with `error_category: "unsafe_destination"` and no connection attempted; a safe resolved address is actually connected to (verified via a stubbed `Net::HTTP#ipaddr=` call) rather than the hostname being re-resolved a second time (FR-046); a non-`https` destination outside the one allow-listed development host is rejected; a 3xx response is recorded as its own outcome, never followed (FR-024); a stubbed response body larger than 4KB results in `response_excerpt` truncated to exactly 4KB, never the full body (FR-036)
- [X] T060 [P] [US4] Service spec addition: a stubbed 2xx response → `outcome: "delivered"`, `http_status` set, `duration_ms` set; a stubbed 4xx/5xx → `outcome: "failed"`, `error_category: "http_error"`, real `http_status` recorded; a stubbed connection-refused/timeout → `outcome: "failed"`, `error_category: "connection_failed"` or `"timeout"`, no `http_status` fabricated (FR-025)
- [X] T061 [P] [US4] Service spec: the monotonic deadline (research.md §8) aborts an attempt whose destination keeps the connection open past 10 seconds total, even if it is still sending bytes within each individual `read_timeout` window
- [X] T062 [P] [US4] Service spec `backend/spec/services/deliveries/dispatcher_spec.rb`: a delivery whose endpoint has `needs_secret_rotation? == true` is recorded as failed with `error_category: "secret_needs_rotation"` and no HTTP request is attempted
- [X] T063 [P] [US4] Request spec addition in `backend/spec/requests/api/v1/event_ingestion_spec.rb`: publishing an event (with WebMock stubbing the destination) never blocks the publish response on the resulting delivery's outcome (FR-011, SC-001 — assert the response returns before the stub is even hit, e.g. via a WebMock delay or a call-count assertion); additionally asserts the response completes in under 500ms against a WebMock stub with an artificial delay on the destination side, as a repeatable proxy for SC-001 (quickstart.md step 2's `time curl` remains the authoritative manual check)
- [X] T064 [P] [US4] Job spec addition in `backend/spec/jobs/delivery_job_spec.rb`: a full claim → dispatch → complete cycle against a WebMock-stubbed 200 response ends with the `Delivery` `delivered` and its `DeliveryAttempt` fully populated; asserts the structured log line from T066 is emitted exactly once per completed attempt and contains none of: the endpoint's signing secret, the API key, or the workspace token

### Implementation for User Story 4

- [X] T065 [US4] Create `backend/app/services/deliveries/safe_request_client.rb`: resolves the destination hostname via `Resolv.new([Resolv::Hosts.new, Resolv::DNS.new.tap { |d| d.timeouts = 2 }])` (research.md §7 — plain `Resolv::DNS` ignores `/etc/hosts`, confirmed); rejects every resolved address against `DestinationSafety` (T015) unless it matches the `DEV_WEBHOOK_RECEIVER_HOSTS` allow-list under `Rails.env.development?`; builds a `Net::HTTP.new(hostname, port)` with `#ipaddr=` set to the validated resolved address (confirmed: SNI and certificate verification still use the hostname, not `ipaddr`, via `Net::HTTP#connect`'s `@address`/`conn_address` split); computes a single monotonic deadline (`Process.clock_gettime(Process::CLOCK_MONOTONIC) + 10`) and derives the connect sub-budget (5s) and the streaming body-read loop's abort point from it, never from `Net::HTTP`'s own per-operation timeouts alone (research.md §8); never follows a redirect; streams and truncates the response body at 4KB; returns a structured outcome (`outcome`, `http_status`, `duration_ms`, `error_category`, `response_excerpt`)
- [X] T066 [US4] Create `backend/app/services/deliveries/dispatcher.rb`: calls `Delivery#claim`; if `nil`, returns; otherwise checks `WebhookEndpoint#needs_secret_rotation?` (records `secret_needs_rotation` and returns if so); otherwise builds the signed request body/headers (event id, delivery id, attempt number, event type, timestamp, and `Deliveries::Signer`'s signature headers per `contracts/webhook-delivery-contract.md`) and calls `SafeRequestClient`; records the outcome via the attempt-scoped, fencing-token-guarded update from research.md §2 (the one also used by `force_fail_if_exhausted`'s counterpart path); after recording the outcome, emits one structured log line (`Rails.logger.info`) built from an explicit field allow-list — application id, endpoint id, event id, delivery id, attempt number, outcome, error category — never a raw model `inspect` (research.md §9, Constitution Principle VIII), on both success and failure paths
- [X] T067 [US4] Modify `backend/app/jobs/delivery_job.rb` (completing T056) to call the real `Deliveries::Dispatcher` instead of its placeholder

**Checkpoint**: A published event with a subscribed, rotated-secret endpoint now results in a real, signed, SSRF-safe outbound HTTP delivery with an accurately recorded outcome.

---

## Phase 9: User Story 6 - Persist delivery attempts and outcomes (Priority: P1)

**Goal**: An application owner (via the API) can always retrieve a delivery's full status, outcome, and per-attempt history.

**Independent Test** (spec.md): Drive delivery records through each defined status/outcome (mocking the HTTP layer) and confirm every required field is present, accurate, and durable across a restart.

### Tests for User Story 6

- [X] T068 [P] [US6] Request spec `backend/spec/requests/api/v1/deliveries_spec.rb`: `GET /api/v1/deliveries` filters by `application_id`/`event_id`/`webhook_endpoint_id`/`status`, newest-first (T017's `direction: :desc`); `GET /api/v1/deliveries/:id` includes every attempt (not only the latest) with `response_excerpt`, per `contracts/deliveries-api.md`; a delivery/attempt from a different workspace is `404`, never a silently empty result (FR-048, Principle V); creates a delivery, then edits and archives its endpoint, then confirms the delivery's `destination_url` and attempt history are unchanged (FR-037)
- [X] T069 [P] [US6] Request spec addition in `backend/spec/requests/api/v1/events_spec.rb`: `GET /api/v1/events` / `GET /api/v1/events/:id` are workspace-token authenticated (not the application API key), list/show embedded `deliveries` summaries including an explicit empty array when none exist
- [X] T070 [P] [US6] Model spec addition in `backend/spec/models/delivery_attempt_spec.rb`: a delivery recovered to `attempts_count: 2` has both attempt rows independently retrievable via `delivery.attempts`, each with its own outcome, not only the most recent reflected in `delivery.status`

### Implementation for User Story 6

- [X] T071 [US6] Create `backend/app/controllers/api/v1/deliveries_controller.rb` (`include AuthenticatesWorkspace`, `include CursorPaginatable`): `index`/`show` per `contracts/deliveries-api.md`, scoped through `Current.workspace.applications`
- [X] T072 [US6] Create `backend/app/controllers/api/v1/events_controller.rb` (`include AuthenticatesWorkspace`, `include CursorPaginatable`): `index`/`show` per `contracts/events-api.md`, embedding each event's `deliveries` summary array
- [X] T073 [US6] Add routes in `backend/config/routes.rb`: `resources :events, only: %i[index show]`, `resources :deliveries, only: %i[index show]`

**Checkpoint**: Every delivery's full history is retrievable through the real API, matching `contracts/deliveries-api.md` and `contracts/events-api.md` exactly.

---

## Phase 10: User Story 8 - Provide a safe local integration test receiver (Priority: P1)

**Goal**: A developer can register the local receiver, deliver to it for real, and verify the signature — proving Stories 4/5's real behavior outside mocked tests.

**Independent Test** (spec.md): Register the receiver as an endpoint in development only, publish an event matching its subscription, confirm it recorded the exact headers/body, verified the signature, and can answer 200/400/500/503 on demand.

### Tests for User Story 8

- [X] T074 [P] [US8] Service spec addition in `backend/spec/services/deliveries/safe_request_client_spec.rb`: a destination matching `DEV_WEBHOOK_RECEIVER_HOSTS` is permitted over `http://` and a private address **only** when `Rails.env.development?`; the identical destination is rejected in a `production`-tagged spec run (FR-044)
- [X] T075 [P] [US8] Request spec addition in `backend/spec/requests/api/v1/endpoints_spec.rb` (MODIFIED): registering an endpoint whose `destination_url` matches the dev allow-list succeeds only under `Rails.env.development?`; the identical URL is rejected under a simulated production env

### Implementation for User Story 8

- [X] T076 [US8] Modify `backend/app/validators/safe_destination_url_validator.rb` and `backend/app/services/deliveries/safe_request_client.rb` (both touch the same allow-list check) to consult `ENV["DEV_WEBHOOK_RECEIVER_HOSTS"]` (comma-separated `host:port` entries) only when `Rails.env.development?`, permitting `http://` and a private/loopback address for those exact entries and nothing else
- [X] T077 [US8] Create `dev-webhook-receiver/receiver.rb`: a `WEBrick` HTTP server exposing `POST /` (captures headers/body, verifies the signature using the identical canonical-string logic in `contracts/webhook-delivery-contract.md`'s reference snippet, answers with the currently configured status), `POST /_control/secret` (sets the secret to verify against — in-memory only), `POST /_control/respond_with` (sets the next response status among 200/400/500/503), and `GET /_control/last` (returns the most recently captured request plus whether its signature verified) — no database access, no persistence
- [X] T078 [US8] Create `dev-webhook-receiver/README.md` documenting how to register an endpoint at it and post its just-revealed secret to `/_control/secret`

**Checkpoint**: The full pipeline (publish → match → claim → sign → SSRF-check → deliver → verify) is provable end to end against a real receiver, in development only.

---

## Phase 11: User Story 7 - Integrate event publishing and delivery inspection into the frontend (Priority: P1)

**Goal**: The dashboard's Events and Deliveries pages show real data, support publishing a real test event, and every other page is correctly labeled or left untouched.

**Independent Test** (spec.md): Publish a real event (dashboard test-publish or the API) and confirm the Events and Deliveries pages reflect it — list, detail, status, payload/response content — with correct loading/success/error/empty states.

### Tests for User Story 7

- [X] T079 [P] [US7] Request spec `backend/spec/requests/api/v1/applications/events_spec.rb`: `POST /api/v1/applications/:application_id/events` (workspace-token auth) publishes on the named application's behalf, rejects a cross-workspace `application_id` as not-found, and calls the identical `Events::Publisher` service `POST /api/v1/events` uses
- [X] T080 [P] [US7] Frontend component test for `frontend/src/features/events/events-page.tsx` (Vitest + RTL): renders real events from a mocked API response; shows loading/error/empty states (FR-041)
- [X] T081 [P] [US7] Frontend component test for `frontend/src/features/deliveries/delivery-detail-sheet.tsx`: a `"processing"` delivery's `useQuery` re-fetches on an interval and stops once the status becomes terminal (SC-008)
- [X] T082 [P] [US7] Playwright e2e spec `frontend/e2e/event-delivery.spec.ts`: create an application + endpoint pointed at the dev receiver (T077) + an API key (US9), publish a real test event from the dashboard, and assert the Deliveries page eventually shows `"delivered"` with a verified signature — the one spec in this feature making a real outbound HTTP call (research.md §10), run against the `docker compose --profile dev` stack

### Implementation for User Story 7

- [X] T083 [US7] Create `backend/app/controllers/api/v1/applications/events_controller.rb` (`include AuthenticatesWorkspace`): `create`, resolving `application` via `Current.workspace.applications.find(params[:application_id])`, calling the same `Events::Publisher` as `event_ingestion_controller.rb`
- [X] T084 [US7] Add the nested route in `backend/config/routes.rb`: `resources :applications do resources :events, only: %i[create], controller: "applications/events" end`
- [X] T085 [P] [US7] Create `frontend/src/lib/api/events.ts` and `frontend/src/lib/api/deliveries.ts` per `contracts/events-api.md` / `contracts/deliveries-api.md`
- [X] T086 [US7] Modify `frontend/src/lib/api/types.ts`: add real `Event`, `Delivery`, `DeliveryAttempt`, `ApplicationApiKey` types/Zod schemas; add `needs_secret_rotation: boolean` to the existing `WebhookEndpoint` type/schema (`contracts/endpoints-api-extension.md`)
- [X] T087 [P] [US7] Create `frontend/src/features/events/queries.ts` and `schemas.ts`
- [X] T088 [US7] Modify `frontend/src/features/events/events-page.tsx` to read real data via T087, infinite-scrolling newest-first
- [X] T089 [US7] Create `frontend/src/features/events/event-detail-sheet.tsx`: full JSON payload, embedded deliveries list, explicit empty-state note when there are none
- [X] T090 [US7] Modify `frontend/src/features/events/publish-event-dialog.tsx` to publish a real event via `POST /api/v1/applications/:id/events` (T083/T084) instead of the mock engine, letting the user pick an application and a currently-supported event type
- [X] T091 [P] [US7] Create `frontend/src/features/deliveries/queries.ts`: includes a `useQuery` with `refetchInterval` that polls while a delivery's `status` is `pending`/`processing` and stops once terminal (SC-008)
- [X] T092 [US7] Modify `frontend/src/features/deliveries/deliveries-page.tsx` and `delivery-detail-sheet.tsx` to read real data via T091, showing each attempt's HTTP status/timing/failure reason
- [X] T093 [US7] Modify `frontend/src/features/deliveries/attempt-timeline.tsx` to render real `DeliveryAttempt[]` instead of the mock shape
- [X] T094 [US7] Modify `frontend/src/features/endpoints/endpoint-detail-sheet.tsx` to surface `needs_secret_rotation` as a visible badge/banner
- [X] T095 [P] [US7] Modify `frontend/src/features/failed-deliveries/failed-deliveries-page.tsx` and `frontend/src/features/overview/overview-page.tsx` to add an explicit, visible "demo data" label (FR-042); no other change — both keep reading the mock engine
- [X] T096 [US7] Modify `frontend/src/features/documentation/documentation-page.tsx`: replace the `VERIFY` snippet with the versioned, timestamp-bound canonical example from `contracts/webhook-delivery-contract.md`; remove the "simulated entirely in your browser" / "nothing leaves your machine" publishing description (FR-030); adds a "Delivery guarantees" section documenting that delivery is at-least-once (never exactly-once) and distinguishing the four separate dedup concerns — publish idempotency, delivery-record uniqueness, worker-execution dedup, and receiver-side dedup (FR-055) — and adds a one-line note of the same at-least-once guidance to `frontend/src/features/deliveries/deliveries-page.tsx`'s own UI copy

**Checkpoint**: Every user-facing part of this feature (Events, Deliveries, API Keys, Endpoints' rotation flag, Documentation, and the demo-data labels) is live.

---

## Phase 12: Polish & Cross-Cutting Concerns

**Purpose**: Final verification and documentation sweep across the whole feature.

- [X] T097 [P] Run `cd backend && bundle exec brakeman` and `bundle exec bundler-audit` (constitution requirement); address or explicitly justify any finding
- [X] T098 [P] Run `cd backend && bundle exec rubocop` and `cd frontend && pnpm tsc --noEmit && pnpm lint`
- [X] T099 [P] Confirm `backend/spec/requests/api/v1/application_api_keys_spec.rb`, `events_spec.rb` (both controllers), `deliveries_spec.rb`, and `endpoints_spec.rb` together cover every item in FR-057's list; add any gap found
- [X] T100 Run `quickstart.md` end to end against the running `docker compose --profile dev` stack (all 8 steps); fix any discrepancy found between the documented behavior and the actual one
- [X] T101 [P] Confirm no signing secret, API key, or workspace token value appears in any log line or error response produced by this feature (SC-006) — grep backend logs from a full quickstart.md run
- [X] T102 Update `README.md` (repo root) with this phase's new environment variables (`DEV_WEBHOOK_RECEIVER_HOSTS`) and the `docker compose --profile dev` instructions for the local receiver

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: No dependencies.
- **Foundational (Phase 2)**: Depends on Setup — BLOCKS all user stories.
- **User Stories (Phases 3–11)**: All depend on Foundational. Unlike a typical feature, these nine P1 stories are **not** mutually independent — the phases above are ordered by genuine build dependency, not spec.md's numbering:
  - **US9** (API keys) first — US1 cannot be tested without a real credential.
  - **US1** (publish) next — needs US9's credential; produces `Event` rows.
  - **US2** (matching/delivery creation) — needs US1's events to match against; produces `Delivery` rows.
  - **US5** (signing) — standalone logic, needed by US4; sequenced here so it's ready before US4 needs it.
  - **US3** (durable dispatch/claim/sweeper) — needs US2's delivery records; uses a stubbed HTTP call so it's testable before US4 exists.
  - **US4** (real HTTP delivery) — needs US2 (records to attempt), US3 (claim mechanics), and US5 (signing); replaces US3's stub.
  - **US6** (read API for attempts/outcomes) — the data already exists from US2–US4; this phase is the read-side API surface.
  - **US8** (dev receiver) — only meaningful once US4/US5 produce real signed deliveries.
  - **US7** (frontend) — needs every backend piece above; last.
- **Polish (Phase 12)**: Depends on all user stories being complete.

### Parallel Opportunities

- All `[P]`-marked Setup and Foundational tasks.
- Within each user story's "Tests" section, every `[P]` task (different files).
- Frontend (`frontend/src/...`) and backend (`backend/app/...`) tasks within the same phase are typically parallel once that phase's shared service/model exists.
- US9, once Foundational is done, has no dependency on any other story's *tasks* finishing (only on the schema existing) and could in principle be staffed in parallel with early US1 scaffolding — but US1's own tests need a real key, so treat US9 as a hard phase-order dependency for a single implementer.

### Within Each User Story

- Tests written first, confirmed failing, then implementation (constitution Principle IX).
- Models before services; services before controllers/jobs; backend before the frontend pieces that consume it.

---

## Parallel Example: User Story 9

```bash
# Launch all tests for User Story 9 together:
Task: "Model spec in backend/spec/models/application_api_key_spec.rb"
Task: "Request spec in backend/spec/requests/api/v1/application_api_keys_spec.rb"
Task: "Factory in backend/spec/factories/application_api_keys.rb"
```

## Parallel Example: User Story 4

```bash
# Launch all tests for User Story 4 together (all different files, all stub HTTP):
Task: "SafeRequestClient SSRF/TOCTOU spec in backend/spec/services/deliveries/safe_request_client_spec.rb"
Task: "SafeRequestClient outcome-recording spec (same file, same task — see T059/T060)"
Task: "Dispatcher secret-needs-rotation spec in backend/spec/services/deliveries/dispatcher_spec.rb"
Task: "Publish-doesn't-block spec addition in backend/spec/requests/api/v1/event_ingestion_spec.rb"
Task: "Full claim-to-delivered cycle spec addition in backend/spec/jobs/delivery_job_spec.rb"
```

---

## Implementation Strategy

### MVP First (Foundational + US9 + US1 + US2)

1. Complete Phase 1: Setup.
2. Complete Phase 2: Foundational (blocks everything).
3. Complete Phase 3 (US9): a real credential exists.
4. Complete Phase 4 (US1): events can be published and durably accepted.
5. Complete Phase 5 (US2): delivery records are correctly created.
6. **STOP and VALIDATE**: at this point, the API durably accepts events and correctly fans them out to delivery records — a real, demonstrable MVP slice — even though no outbound HTTP happens yet.

### Incremental Delivery

1. Foundational → MVP (US9 + US1 + US2) → demo "events are accepted and matched."
2. Add US5 + US3 + US4 → demo "deliveries are actually, safely, and reliably sent."
3. Add US6 → demo "every delivery's history is inspectable via the API."
4. Add US8 → demo "the pipeline is provably correct against a real receiver."
5. Add US7 → demo "the whole thing is usable from the dashboard" (the feature's actual Done state).

### Notes

- `[P]` tasks touch different files with no incomplete-task dependency.
- `[US#]` labels match spec.md's own numbering exactly, even where the phase order above does not.
- Every Functional Requirement (FR-001–FR-057) and Success Criterion (SC-001–SC-010) in spec.md is covered by at least one task above; FR-057's own test-coverage list is the basis for T020–T096's test tasks and re-checked in T099.
- Commit after each task or logical group; stop at any phase checkpoint to validate that story independently per `quickstart.md`.
