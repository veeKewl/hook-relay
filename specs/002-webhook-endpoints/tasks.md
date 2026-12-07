---

description: "Task list for Webhook Endpoints & Event Subscriptions"
---

# Tasks: Webhook Endpoints & Event Subscriptions

**Input**: Design documents from `/specs/002-webhook-endpoints/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/ (endpoints-api.md, event-subscriptions-api.md, event-types-api.md, applications-api-extension.md), quickstart.md

**Tests**: Included — FR-029 and constitution Principle IX require automated test coverage for every behavior in this feature.

**Organization**: Tasks are grouped by user story (from spec.md, priority order P1→P3) so each story can be implemented, tested, and demoed independently.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependency on an incomplete task)
- **[Story]**: Which user story this task belongs to (US1–US5); Setup/Foundational/Polish tasks carry no story label
- Every task names its exact file path(s)

## Path Conventions

Existing "web application" layout per plan.md: `backend/` (Rails API) and `frontend/` (React SPA).

---

## Phase 1: Setup

**Purpose**: New tables this feature needs, with no model/controller logic yet.

- [X] T001 Migration `backend/db/migrate/<timestamp>_create_webhook_endpoints.rb`: `webhook_endpoints` table — `id` uuid PK default `gen_random_uuid()`; `application_id` uuid FK → applications, not null, indexed; `name` string not null; `destination_url` string not null; `description` text nullable; `status` string not null default `"active"`; `signing_secret_digest` string not null; `signing_secret_prefix` string not null; `secret_rotated_at` datetime not null; timestamps. Add an index on `application_id` and a composite index on `(application_id, status)` (data-model.md "WebhookEndpoint" → Indexes).
- [X] T002 [P] Migration `backend/db/migrate/<timestamp>_create_event_subscriptions.rb`: `event_subscriptions` table — `id` uuid PK default `gen_random_uuid()`; `webhook_endpoint_id` uuid FK → webhook_endpoints, not null, indexed; `event_type` string not null; `created_at` datetime not null (no `updated_at` — a subscription is created or deleted, never edited). Add a unique index on `(webhook_endpoint_id, event_type)` (data-model.md "EventSubscription" → Indexes).
- [X] T003 [P] Migration `backend/db/migrate/<timestamp>_add_supported_event_types_to_applications.rb`: add nullable `supported_event_types` column, type `text[]` (array of string), to `applications` (data-model.md "Application, extended"). `NULL` is the default for every row, including existing ones — no backfill needed.
- [X] T004 Run `bin/rails db:migrate` from `backend/` and commit the regenerated `backend/db/structure.sql`.

**Checkpoint**: Schema exists for both new tables and the `Application` extension. No model/controller code yet.

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: The event-type catalog, shared associations, the pagination concern, and the `Application` extension every user story builds on.

**⚠️ CRITICAL**: No user story task may start until this phase is complete.

- [X] T005 Create `backend/app/models/event_type.rb`: a plain Ruby module `EventType` with `CATALOG = %w[order.created order.updated order.cancelled payment.succeeded payment.failed invoice.paid customer.created subscription.updated].freeze` (the existing frontend mock engine's exact 8 event-type strings — research.md §4), `self.valid?(name)` (membership in `CATALOG`), and `self.supported_by?(application, name)` (returns `valid?(name)` when `application.supported_event_types.nil?`, else `application.supported_event_types.include?(name)`) (data-model.md "EventType").
- [X] T006 [P] Extract the cursor-pagination logic currently inline in `backend/app/controllers/api/v1/applications_controller.rb` (`DEFAULT_LIMIT`/`MAX_LIMIT` constants, `clamp_limit`, `encode_cursor`, `apply_cursor`) into a new concern `backend/app/controllers/concerns/cursor_paginatable.rb` (research.md §7), and update `ApplicationsController` to `include CursorPaginatable` with **identical** behavior — the existing `backend/spec/requests/api/v1/applications_spec.rb` must still pass unchanged after this refactor.
- [X] T007 [P] Add `has_many :webhook_endpoints, through: :applications` to `backend/app/models/workspace.rb`, and `has_many :webhook_endpoints, dependent: :restrict_with_exception` to `backend/app/models/application.rb` (data-model.md "Application, extended" → New association).
- [X] T008 In `backend/app/models/application.rb`, add a validation that every element of `supported_event_types` (when not `nil`) is a member of `EventType::CATALOG`, rejecting an invalid entry with a field-level `422 validation_failed` error naming it (data-model.md; contracts/applications-api-extension.md). In `backend/app/controllers/api/v1/applications_controller.rb`, permit `supported_event_types` (array or `null`) in both `create_params` and `update_params`, editable regardless of the application's own `active`/`archived` status (contracts/applications-api-extension.md's "Decision" note).
- [X] T009 Create `backend/app/controllers/api/v1/event_types_controller.rb` (`include AuthenticatesWorkspace`; `#index` renders `{ data: EventType::CATALOG }`), and add `get "event_types", to: "api/v1/event_types#index"` under the existing `namespace :api do namespace :v1 do` block in `backend/config/routes.rb` (contracts/event-types-api.md).
- [X] T010 [P] Request spec `backend/spec/requests/api/v1/event_types_spec.rb`: `401` when `X-Workspace-Token` is missing/invalid; `200` returning all 8 catalog strings for any valid workspace token, identical regardless of which workspace (contracts/event-types-api.md).
- [X] T011 [P] Request spec addition to `backend/spec/requests/api/v1/applications_spec.rb` ("supported_event_types" section): a newly created application's `supported_event_types` is `null`; `PATCH` can set it to a valid subset and can revert it to `null`; `PATCH` with an entry not in `EventType::CATALOG` returns `422` naming the invalid entry; editable while the application is archived (contracts/applications-api-extension.md).
- [X] T012 [P] Model spec addition to `backend/spec/models/application_spec.rb` ("supported_event_types" section): `nil` is valid; a valid subset of `EventType::CATALOG` is valid; an entry outside `EventType::CATALOG` is invalid (data-model.md).
- [X] T013 [P] FactoryBot factories `backend/spec/factories/webhook_endpoints.rb` (valid defaults: `destination_url` `"https://example.com/hooks/test"`, associated `:application`) and `backend/spec/factories/event_subscriptions.rb` (valid default `event_type` from `EventType::CATALOG`, associated `:webhook_endpoint`).

**Checkpoint**: Event-type catalog, shared associations, pagination concern, and the `Application` extension all exist and are tested. `webhook_endpoints`/`event_subscriptions` tables exist but have no model or controller yet — ready for User Story 1.

---

## Phase 3: User Story 1 - Register a webhook endpoint (Priority: P1) 🎯 MVP

**Goal**: An application owner can register a webhook endpoint for one of their applications — name, HTTPS destination URL, optional description, initial status, and zero or more initial event subscriptions — receiving a signing secret shown exactly once (spec User Story 1).

**Independent Test**: Submit a valid endpoint registration for an existing application and confirm it is created, persisted with a unique id and a one-time signing secret, and immediately retrievable, independent of edit/subscription-management/secret-reveal capability.

### Tests for User Story 1

- [X] T014 [P] [US1] Model spec `backend/spec/models/webhook_endpoint_spec.rb`: `name` presence and length 1..100; `destination_url` presence, must be `https://`, rejects a literal loopback/private/link-local IP (v4 and bracketed v6) and the hostnames `localhost`, `metadata.google.internal`, `metadata.goog` (research.md §2); `status` defaults to `"active"`; on create, a signing secret is generated, `signing_secret_digest` holds only its bcrypt hash (never equal to the plaintext), `signing_secret_prefix` is set and display-safe, and `secret_rotated_at` is set to the creation time.
- [X] T015 [P] [US1] Model spec `backend/spec/models/event_subscription_spec.rb`: `event_type` must be a member of `EventType::CATALOG`; rejected if not currently in the owning application's `supported_event_types` (`EventType.supported_by?`); `(webhook_endpoint_id, event_type)` uniqueness is enforced.
- [X] T016 [P] [US1] Request spec `backend/spec/requests/api/v1/endpoints_spec.rb` ("create/show" section): `POST /api/v1/endpoints` returns `201` with the created object including a one-time `signing_secret`, and with the requested `subscribed_event_types` when `event_types` is provided (spec User Story 1 scenario 1); `422` for a blank name, a non-HTTPS/malformed/private-IP destination URL (spec scenario 2), and an `event_types` entry unsupported by the owning application (spec scenario 4) — in every `422` case, nothing is persisted (no endpoint, no subscription); `404` when `application_id` doesn't exist or belongs to a different workspace (spec scenario 5); `GET /api/v1/endpoints/:id` returns the object **without** `signing_secret`.

### Implementation for User Story 1

- [X] T017 [US1] Create `backend/app/validators/safe_destination_url_validator.rb`: a custom `ActiveModel::EachValidator` implementing research.md §2's registration-time checks — well-formed URL, `https://` scheme only; for a literal IP hostname, reject via Ruby's `IPAddr#loopback?`/`#link_local?`/`#private?`; for a non-IP hostname, reject an exact/subdomain match against `%w[localhost metadata.google.internal metadata.goog]`. Include an inline comment citing FR-004: this check is deliberately registration-time-only and does not perform DNS resolution.
- [X] T018 [US1] Create `backend/app/models/webhook_endpoint.rb`: `belongs_to :application`; `has_many :event_subscriptions, dependent: :destroy`; `validates :name, presence: true, length: { maximum: 100 }` plus a minimum of 1 non-blank character; `validates :destination_url, presence: true, safe_destination_url: true`; `validates :status, inclusion: { in: %w[active disabled archived] }`, default `"active"`; a `before_create` callback that generates `"whsec_" + SecureRandom.hex(24)`, stores `signing_secret_digest = BCrypt::Password.create(secret)`, `signing_secret_prefix = secret.first(14)` (the `"whsec_"` prefix plus its first 8 hex characters), `secret_rotated_at = Time.current`, and exposes the plaintext only via a transient (non-persisted) reader cleared after being read once (data-model.md "WebhookEndpoint"; research.md §3).
- [X] T019 [US1] Create `backend/app/models/event_subscription.rb`: `belongs_to :webhook_endpoint`; `validates :event_type, inclusion: { in: EventType::CATALOG }`; a custom validation rejecting an `event_type` not currently in `EventType.supported_by?(webhook_endpoint.application, event_type)` with a field-level error naming the type; `validates :event_type, uniqueness: { scope: :webhook_endpoint_id }` (data-model.md "EventSubscription").
- [X] T020 [US1] Add `resources :endpoints, only: %i[create show]` under the existing `namespace :api do namespace :v1 do` block in `backend/config/routes.rb`.
- [X] T021 [US1] Create `backend/app/controllers/api/v1/endpoints_controller.rb` (`include AuthenticatesWorkspace`): `#create` resolves the application via `Current.workspace.applications.find(params[:application_id])` (`404` via `rescue_from ActiveRecord::RecordNotFound`, already handled by `BaseController`), builds the endpoint, and — inside a single `ActiveRecord::Base.transaction` — creates each requested `event_types` entry as an `EventSubscription`; any validation failure (endpoint or any subscription) rolls back the whole create and renders `422` with the first failure's details (contracts/endpoints-api.md's atomicity note). `#show` resolves via `Current.workspace.webhook_endpoints.find(params[:id])` (Workspace→Application→WebhookEndpoint, `404` otherwise).
- [X] T022 [US1] In `endpoints_controller.rb`, add private `serialize(endpoint)` (standard shape: `id`, `application_id`, `name`, `destination_url`, `description`, `status`, `signing_secret_prefix`, `secret_rotated_at`, `subscribed_event_types` (its subscriptions' `event_type` values), `created_at`, `updated_at`) and `serialize_with_secret(endpoint, secret)` (adds `signing_secret`) per contracts/endpoints-api.md's two object shapes; `#create` renders `201` via the latter, `#show` via the former.

### Frontend for User Story 1

- [X] T023 [P] [US1] Add to `frontend/src/lib/api/types.ts`: `EndpointStatus = 'active' | 'disabled' | 'archived'`, `WebhookEndpoint` interface (`id`, `application_id`, `name`, `destination_url`, `description: string | null`, `status: EndpointStatus`, `signing_secret_prefix`, `secret_rotated_at`, `subscribed_event_types: string[]`, `created_at`, `updated_at`), `WebhookEndpointWithSecret extends WebhookEndpoint` (`signing_secret: string`), `EventSubscription` (`id`, `event_type`, `created_at`); extend `Application` with `supported_event_types: string[] | null` (contracts/endpoints-api.md, contracts/applications-api-extension.md).
- [X] T024 [P] [US1] Create `frontend/src/lib/api/event-types.ts`: `getEventTypes(): Promise<ListResponse<string>>` calling `GET /api/v1/event_types` via the existing `apiRequest` http client (contracts/event-types-api.md).
- [X] T025 [US1] Create `frontend/src/lib/api/endpoints.ts`: `createEndpoint(payload): Promise<ItemResponse<WebhookEndpointWithSecret>>` and `getEndpoint(id): Promise<ItemResponse<WebhookEndpoint>>`, mirroring `frontend/src/lib/api/applications.ts`'s shape (contracts/endpoints-api.md).
- [X] T026 [P] [US1] Create `frontend/src/features/endpoints/schemas.ts`: `endpointFormSchema` (Zod) — `name` (1–100 chars, trimmed), `destination_url` (`.url()` plus a `.startsWith('https://')` refinement), `description` (optional, ≤1000 chars), `status` (enum, default `'active'`), `event_types` (array of strings, default `[]`).
- [X] T027 [US1] Create `frontend/src/features/endpoints/queries.ts`: `useCreateEndpoint()` (`useMutation`, invalidates the `'real-endpoints'` query key namespace) and `useEndpoint(id)` (`useQuery`), mirroring `frontend/src/features/applications/queries.ts`'s pattern (list/update hooks added in User Story 3).
- [X] T028 [US1] Modify `frontend/src/features/endpoints/endpoint-form-sheet.tsx`: replace its mock-engine-backed create path with `useCreateEndpoint` and an application `<Select>` sourced from `useApplicationsList`; the event-type `<Checkbox>` multiselect is sourced from `getEventTypes`/`useQuery`, filtered to the selected application's `supported_event_types` (all of `EventType` catalog when `null`); on a successful create, open a dedicated secret-reveal dialog showing the response's one-time `signing_secret` with a copy action and an explicit "you will not see this again" notice; surface field-level `422` errors from the API on the matching form field.
- [X] T029 [P] [US1] Vitest test `frontend/src/features/endpoints/endpoint-form-sheet.test.tsx`: submitting valid input calls `useCreateEndpoint` with the expected payload (including selected `event_types`); an invalid `destination_url` or blank `name` shows its validation error without calling the mutation; a successful create's response secret appears in the reveal dialog.

**Checkpoint**: User Story 1 is independently complete, tested, and demoable — an endpoint (with optional initial subscriptions) can be registered end to end, with its secret shown exactly once.

---

## Phase 4: User Story 2 - Manage event subscriptions (Priority: P1)

**Goal**: An application owner can add and remove an existing endpoint's event-type subscriptions independently of its other fields, with duplicates and unsupported types rejected (spec User Story 2).

**Independent Test**: Create an endpoint, add and remove individual event-type subscriptions, and confirm its current subscription set is always accurate, independent of list/search or secret-management capability.

### Tests for User Story 2

- [X] T030 [P] [US2] Request spec `backend/spec/requests/api/v1/event_subscriptions_spec.rb`: `POST .../event_subscriptions` returns `201` and adds the subscription (spec scenario 1); a duplicate `event_type` returns `200` with `error.code: "already_subscribed"` alongside the existing (unchanged) subscription, not a `422` (spec scenario 3); an unsupported `event_type` returns `422` naming it; `DELETE .../event_subscriptions/:id` returns `200` and removes only that subscription, leaving the endpoint's other subscriptions untouched (spec scenario 2); `DELETE` with an unknown id, or an id belonging to a different endpoint, returns `404`; every action on a nonexistent or cross-workspace `:endpoint_id` returns `404` before touching subscription data.

### Implementation for User Story 2

- [X] T031 [US2] Create `backend/app/controllers/api/v1/event_subscriptions_controller.rb` (`include AuthenticatesWorkspace`): a `before_action` resolves `@endpoint = Current.workspace.webhook_endpoints.find(params[:endpoint_id])` (`404` otherwise); `#create` builds a subscription on `@endpoint.event_subscriptions`; if it fails uniqueness validation specifically, re-find and render `200` with `error.code: "already_subscribed"` plus the existing record; any other validation failure renders `422`; `#destroy` finds the subscription by `params[:id]` scoped to `@endpoint.event_subscriptions` (`404` if not found under this endpoint) and destroys it, rendering `{ data: { id:, deleted: true } }` (contracts/event-subscriptions-api.md).
- [X] T032 [US2] Add nested `resources :event_subscriptions, only: %i[create destroy]` inside the `resources :endpoints` block in `backend/config/routes.rb` (research.md §6 — addressed by the subscription's own id, never by the event-type string in the URL).

### Frontend for User Story 2

- [X] T033 [US2] Add `createEventSubscription(endpointId, eventType)` and `deleteEventSubscription(endpointId, subscriptionId)` to `frontend/src/lib/api/endpoints.ts` (contracts/event-subscriptions-api.md).
- [X] T034 [US2] Add `useAddEventSubscription()` and `useRemoveEventSubscription()` mutations to `frontend/src/features/endpoints/queries.ts`, each invalidating the affected endpoint's query key on success.
- [X] T035 [US2] Modify `frontend/src/features/endpoints/subscribed-events-list.tsx`: render the endpoint's current subscriptions with a remove control per item, and an "add subscription" control offering only event types not yet subscribed and within the owning application's supported set; wire both to the T034 mutations; a duplicate-add API response (`already_subscribed`) shows a brief non-error confirmation rather than an error toast.
- [X] T036 [P] [US2] Vitest test `frontend/src/features/endpoints/subscribed-events-list.test.tsx`: adding calls `useAddEventSubscription` with the chosen event type; removing calls `useRemoveEventSubscription` with the chosen subscription id; an `already_subscribed` response does not render as an error.

**Checkpoint**: User Stories 1 AND 2 both work independently — endpoints can be created and their subscriptions managed afterward.

---

## Phase 5: User Story 3 - View, search, and manage endpoints (Priority: P1)

**Goal**: An application owner can list, search, filter, view, edit, enable/disable, and archive endpoints from the dashboard, with any status reachable directly from any other (spec User Story 3; Clarifications).

**Independent Test**: Seed several endpoints (active, disabled, archived, across applications), confirm the list reflects them accurately and search/filtering narrows results correctly, and confirm edit/status changes each take effect and persist, independent of subscription or secret-management capability.

### Tests for User Story 3

- [X] T037 [P] [US3] Request spec addition to `backend/spec/requests/api/v1/endpoints_spec.rb` ("index/update" section): `GET /api/v1/endpoints` defaults to `status=active`; `q` narrows by partial, case-insensitive `name` match; `application_id` filters to one application (an unknown/foreign `application_id` yields `data: []`, not `404` — contracts/endpoints-api.md); `status` filters across all three values; seeding 30+ endpoints and following `meta.next_cursor` across two calls returns every endpoint exactly once with no duplicates/gaps; `PATCH` updates `name`/`destination_url`/`description`/`status`, and every one of the six status-pair transitions (active→disabled, active→archived, disabled→active, disabled→archived, archived→active, archived→disabled) succeeds with `200` and no special-case rejection (Clarifications); `PATCH` on a `disabled` or `archived` endpoint still succeeds (not rejected) (Clarifications).
- [X] T038 [P] [US3] Model spec addition to `backend/spec/models/webhook_endpoint_spec.rb` ("status transitions" section): every status value is independently valid regardless of the record's current status — no guard rejects any transition (data-model.md "State transitions").

### Implementation for User Story 3

- [X] T039 [US3] Extend the route in `backend/config/routes.rb` to `resources :endpoints, only: %i[create show index update]`.
- [X] T040 [US3] Implement `#index` in `backend/app/controllers/api/v1/endpoints_controller.rb`: `include CursorPaginatable` (from T006); scope `Current.workspace.webhook_endpoints.where(status: params[:status].presence || "active")`, further filtered by `application_id` (exact match) and `q` (`name ILIKE`) when present, ordered `(created_at: :asc, id: :asc)`, paginated via the shared concern's cursor/limit handling, rendering `{ data: [...], meta: { next_cursor:, limit: } }` identically in shape to `GET /api/v1/applications` (contracts/endpoints-api.md).
- [X] T041 [US3] Implement `#update` in `endpoints_controller.rb`: permits `name`, `destination_url`, `description`, `status` (never `application_id`); calls `endpoint.update(...)` and renders `200` with the serialized object or `422` with validation details — no status-dependent guard of any kind (research.md §5; contracts/endpoints-api.md).

### Frontend for User Story 3

- [X] T042 [US3] Add `listEndpoints(params)` and `updateEndpoint(id, payload)` to `frontend/src/lib/api/endpoints.ts`, mirroring `frontend/src/lib/api/applications.ts`'s `listApplications`/`updateApplication` shape (contracts/endpoints-api.md).
- [X] T043 [US3] Add `useEndpointsList(filters)` (`useInfiniteQuery`, mirroring `useApplicationsList`) and `useUpdateEndpoint()` to `frontend/src/features/endpoints/queries.ts`.
- [X] T044 [US3] Modify `frontend/src/features/endpoints/endpoints-page.tsx`: replace its mock-engine-backed data (`hooks/use-endpoints.ts`) with `useEndpointsList`; add a search input (`q`), an application filter, and a status filter (Active/Disabled/Archived); infinite-scroll loading; a clear empty state when a search/filter matches nothing (spec User Story 3 scenario 2).
- [X] T045 [US3] Create `frontend/src/features/endpoints/endpoint-detail-sheet.tsx` (new, mirrors `frontend/src/features/applications/application-detail-sheet.tsx`): view full details; an edit form for `name`/`destination_url`/`description`; enable/disable and archive controls, each calling `useUpdateEndpoint`, with an `AlertDialog` confirmation before archiving (spec User Story 3 scenario 5); loading/error/success states.
- [X] T046 [P] [US3] Vitest test `frontend/src/features/endpoints/endpoints-page.test.tsx`: typing a search term narrows the rendered list to a mocked matching subset; a filter combination matching nothing renders the empty state.
- [X] T047 [P] [US3] Vitest test `frontend/src/features/endpoints/endpoint-detail-sheet.test.tsx`: submitting the edit form calls `useUpdateEndpoint` with only the changed fields; clicking archive requires confirming the dialog before the mutation fires; disabling does not show a confirmation dialog (only archiving does, per spec User Story 3 scenario 5 vs. scenario 4).

**Checkpoint**: User Stories 1, 2, AND 3 all work independently — the main Endpoints page is fully real-data-backed with search, filter, edit, and status management.

---

## Phase 6: User Story 4 - Manage webhook signing secrets (Priority: P2)

**Goal**: An application owner can rotate an endpoint's signing secret on demand, seeing the new plaintext exactly once, with the previous secret invalidated immediately (spec User Story 4).

**Independent Test**: Create an endpoint, confirm its secret is revealed once and never again via the standard API, and rotate the secret to confirm a new one is generated and revealed exactly once, independent of subscription or list/search capability.

### Tests for User Story 4

- [X] T048 [P] [US4] Request spec addition to `backend/spec/requests/api/v1/endpoints_spec.rb` ("rotate_secret" section): `POST .../rotate_secret` returns `200` with a new one-time `signing_secret` different from the one returned at creation, and a new `signing_secret_prefix`/`secret_rotated_at`; succeeds identically regardless of the endpoint's current status (active/disabled/archived — Clarifications); `404` for a nonexistent or cross-workspace id.
- [X] T049 [P] [US4] Model spec addition to `backend/spec/models/webhook_endpoint_spec.rb` ("#rotate_secret!" section): rotating changes `signing_secret_digest` (the old plaintext no longer verifies against the new digest) and `signing_secret_prefix`, and advances `secret_rotated_at`; the plaintext secret returned by `#rotate_secret!` is never itself persisted to any column, and is absent from `record.to_s`/`record.inspect`/`record.errors` output (FR-011 non-leak assertion).

### Implementation for User Story 4

- [X] T050 [US4] Add `#rotate_secret!` to `backend/app/models/webhook_endpoint.rb`: regenerates a secret using the same generation logic as `before_create` (T018), updates `signing_secret_digest`/`signing_secret_prefix`/`secret_rotated_at`, saves, and returns the new plaintext via the same transient reader used at creation.
- [X] T051 [US4] Add a `member do post :rotate_secret end` block to the `resources :endpoints` route in `backend/config/routes.rb`.
- [X] T052 [US4] Add `#rotate_secret` to `backend/app/controllers/api/v1/endpoints_controller.rb`: resolves the endpoint (`404` per T021's pattern), calls `#rotate_secret!`, and renders `200` via `serialize_with_secret` (T022) — permitted regardless of the endpoint's current status (Clarifications).

### Frontend for User Story 4

- [X] T053 [US4] Add `rotateEndpointSecret(id)` to `frontend/src/lib/api/endpoints.ts`.
- [X] T054 [US4] Add `useRotateEndpointSecret()` to `frontend/src/features/endpoints/queries.ts`.
- [X] T055 [US4] Add a "Rotate secret" control to `frontend/src/features/endpoints/endpoint-detail-sheet.tsx`, behind an `AlertDialog` confirming that "the previous secret will stop working for verification immediately" (spec User Story 4 scenario 3), reusing the T028 secret-reveal dialog to show the new one-time secret on confirm.
- [X] T056 [P] [US4] Vitest test addition to `frontend/src/features/endpoints/endpoint-detail-sheet.test.tsx`: clicking "Rotate secret" shows the invalidation-warning confirmation; confirming calls `useRotateEndpointSecret` and opens the reveal dialog with the new secret.

**Checkpoint**: User Stories 1–4 all work independently — secrets can be revealed once and rotated safely.

---

## Phase 7: User Story 5 - Restrict which event types an application supports (Priority: P3)

**Goal**: An application owner can narrow (or widen) which event types their application supports via the existing Application edit screen, constraining which event types can be chosen for that application's endpoints (spec User Story 5; Clarifications). The backend half of this (validation, persistence) was already built in Phase 2 (T008) because it is shared infrastructure every other story's validation depends on — this phase is the user-facing frontend capability and its own endpoint-listing addition.

**Independent Test**: Edit an existing application's supported event types, remove one, and confirm it can no longer be chosen for a new or existing endpoint subscription on that application, while other applications are unaffected, independent of endpoint registration or subscription-removal capability.

### Implementation for User Story 5

- [X] T057 [US5] Extend `UpdateApplicationPayload` in `frontend/src/lib/api/applications.ts` to include `supported_event_types?: string[] | null`.
- [X] T058 [US5] Modify `frontend/src/features/applications/application-detail-sheet.tsx`: add a "Supported event types" section — a multiselect (using `getEventTypes`) that displays "All event types" when the application's `supported_event_types` is `null`, lets the owner narrow/widen it via `useUpdateApplication`, and lists the application's own endpoints (via `useEndpointsList({ application_id: application.id })`, alongside their status and subscribed event types) per FR-026.
- [X] T059 [P] [US5] Vitest test addition to `frontend/src/features/applications/application-detail-sheet.test.tsx`: toggling an event type off and saving calls `useUpdateApplication` with the updated array; the application's endpoints render in the sheet.

**Checkpoint**: All five user stories independently pass — the full feature is complete.

---

## Phase 8: Polish & Cross-Cutting Concerns

**Purpose**: Final repo-wide quality gates and end-to-end validation, per the constitution's Development Workflow & Quality Gates.

- [X] T060 [P] Playwright e2e `frontend/e2e/webhook-endpoints.spec.ts`: the full register → subscribe → search/filter → edit → disable → archive → rotate-secret → restore journey through the real backend (quickstart.md §2–7, §10).
- [X] T061 [P] Playwright e2e addition to `frontend/e2e/webhook-endpoints.spec.ts` covering the application-level supported-event-types edit flow: narrow an application's supported set, confirm a now-unsupported type can no longer be subscribed, confirm the application's endpoint list renders (quickstart.md §5, §10.3).
- [X] T062 [P] Manual regression pass confirming `/events`, `/deliveries`, `/failed-deliveries`, `/api-keys` still function unchanged against the existing mock engine (FR-027; quickstart.md §10.4) — no test code should reference these pages' real-API migration, since none occurred.
- [X] T063 [P] Run `bundle exec rubocop`, `bundle exec brakeman -q`, and `bundle exec bundle-audit check` from `backend/`; fix any finding touching new code.
- [X] T064 [P] Run `pnpm typecheck`, `pnpm lint`, `pnpm format:check`, and `pnpm test` from `frontend/`; fix any finding touching new/changed code.
- [X] T065 Update the root `README.md` "Project status" section: Webhook Endpoints & Event Subscriptions is implemented; event ingestion/delivery remain Phase 5+/mock, per FR-027.
- [X] T066 Walk through every section of `quickstart.md` manually (or via its curl commands) against the running Docker Compose stack and confirm each still matches actual behavior.

---

## Dependencies & Execution Order

- **Phase 1 (Setup)** → **Phase 2 (Foundational)**: strictly sequential; Phase 2 blocks every user story.
- **User Stories (Phases 3-7)**: each is independently testable and deployable once Phase 2 is done. Recommended order follows spec priority (P1→P3) since US2–US4's frontend work extends components US1/US3 create (`endpoint-form-sheet.tsx`, `endpoint-detail-sheet.tsx`) — but a team could reassign US2/US3/US4 to different people working in parallel once US1 exists, since their backend actions touch disjoint controller methods, and US5 has no backend dependency on US1-US4 at all (only on Phase 2's T008).
- **Phase 8 (Polish)**: after all user stories in scope are complete.
- Within every phase, **[P]**-marked tasks touch different files than any other incomplete task in that phase and can run in parallel; unmarked tasks either touch a file another task in the same phase also touches, or depend on one of those tasks' output (e.g. T021 needs T018's model before it can build a `WebhookEndpoint`).

## Parallel Execution Examples

- **Phase 1**: T002 and T003 (different migration files) in parallel; T001 can run alongside them too (also a different file) — all three before T004.
- **Phase 2**: T006 and T007 (different files) in parallel once T005 exists; T010/T011/T012 (different spec files) in parallel once T008/T009 exist; T013 (factories) in parallel with the controller/route work.
- **Phase 3 (US1)**: T014/T015/T016 (tests, different spec files) in parallel; T023/T024/T026 (frontend, different files) in parallel once the backend contract is stable; T029 after T028.
- **Phase 5 (US3)**: T037/T038 (tests) in parallel; T046/T047 (different test files) in parallel once T044/T045 exist.

## Implementation Strategy

**MVP = Phase 1 + Phase 2 + Phase 3 (User Story 1)**: an authenticated workspace can register a webhook endpoint, with initial subscriptions and a one-time secret, through the real API and UI. This matches spec.md's own framing of User Story 1 as the smallest slice that delivers real configuration value.

**Incremental delivery**: ship Phase 3 (US1), then Phase 4 (US2) for subscription management, then Phase 5 (US3) for the full dashboard experience, then Phases 6-7 (US4-US5) as time allows — each phase is a complete, independently demoable increment per its own Checkpoint above. Phase 8 (Polish) runs once after whichever phases are in scope for a given release.
