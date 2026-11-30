---

description: "Task list for Application Management"
---

# Tasks: Application Management

**Input**: Design documents from `/specs/001-application-management/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/applications-api.md, quickstart.md

**Tests**: Included — FR-018 and constitution Principle IX require automated test coverage for every behavior in this feature.

**Organization**: Tasks are grouped by user story (from spec.md, priority order P1→P5) so each story can be implemented, tested, and demoed independently.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependency on an incomplete task)
- **[Story]**: Which user story this task belongs to (US1–US5); Setup/Foundational/Polish tasks carry no story label
- Every task names its exact file path(s)

## Path Conventions

Existing "web application" layout per plan.md: `backend/` (Rails API) and `frontend/` (React SPA).

---

## Phase 1: Setup

**Purpose**: Shared infrastructure every later phase needs, with no feature logic yet.

- [X] T001 [P] Enable the `pgcrypto` extension via a new migration `backend/db/migrate/<timestamp>_enable_pgcrypto.rb` (`enable_extension "pgcrypto"`), required for `gen_random_uuid()` primary keys (research.md §1, data-model.md).
- [X] T002 [P] Create `frontend/src/lib/api/` directory with an empty `index.ts` barrel file, the home for this feature's real API client, kept separate from `frontend/src/lib/mock-engine/` per research.md §4 and FR-017.

**Checkpoint**: Migration framework ready; frontend has a place for real-API code that unrelated pages will never import.

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: The `Workspace`/`Application` schema, models, auth seam, and shared frontend types every user story builds on.

**⚠️ CRITICAL**: No user story task may start until this phase is complete.

- [X] T003 [P] Migration `backend/db/migrate/<timestamp>_create_workspaces.rb`: `workspaces` table — `id` uuid PK default `gen_random_uuid()`, `name` string not null, `api_token` string not null, unique index, timestamps (data-model.md "Workspace").
- [X] T004 [P] Migration `backend/db/migrate/<timestamp>_create_applications.rb`: `applications` table — `id` uuid PK default `gen_random_uuid()`; `workspace_id` uuid FK → workspaces, not null, indexed; `name` string not null; `description` text nullable; `environment` string not null default `"development"`; `status` string not null default `"active"`; `archived_at` datetime nullable; timestamps. Add a unique index on `(workspace_id, lower(name))` and a plain index on `(workspace_id, status)` (data-model.md "Application" → Indexes).
- [X] T005 `Workspace` model `backend/app/models/workspace.rb`: `has_many :applications`; validates `name` and `api_token` present, `api_token` unique.
- [X] T006 `Application` model `backend/app/models/application.rb`: `belongs_to :workspace`; validates `name` present, length **2..100** (data-model.md), uniqueness scoped to `workspace_id` comparing `lower(trim(name))` (FR-002); validates `description` length **maximum 1000** when present; `environment` inclusion in `%w[development staging production]` (data-model.md, spec Assumptions), default `"development"`; `status` inclusion in `%w[active archived]`, default `"active"`.
- [X] T007 [P] FactoryBot factories `backend/spec/factories/workspaces.rb` and `backend/spec/factories/applications.rb` (valid defaults; `application` factory associated to a `workspace`).
- [X] T008 `Current` attributes class `backend/app/models/current.rb` (`Current.workspace`) plus `AuthenticatesWorkspace` concern `backend/app/controllers/concerns/authenticates_workspace.rb`: a `before_action` that reads the `X-Workspace-Token` header, finds the matching `Workspace`, sets `Current.workspace`, and renders `401 { "error": { "code": "unauthenticated", ... } }` (contracts/applications-api.md) when missing/invalid. Include this concern in `backend/app/controllers/api/v1/base_controller.rb` (research.md §2, FR-015).
- [X] T009 [P] Shared frontend type `frontend/src/lib/api/types.ts`: `Application` interface mirroring data-model.md exactly (`id`, `name`, `description: string | null`, `environment: 'development' | 'staging' | 'production'`, `status: 'active' | 'archived'`, `created_at`, `updated_at`, `archived_at: string | null`), plus the shared `ApiErrorShape` matching contracts/applications-api.md's error envelope.
- [X] T010 [P] Frontend `frontend/src/lib/api/http-client.ts`: a `fetch` wrapper that sends `X-Workspace-Token`, parses the `{ data, meta }` / `{ error }` envelope from contracts/applications-api.md, and throws a typed `ApiError` (using `ApiErrorShape` from T009) on any non-2xx response.
- [X] T011 Update `backend/db/seeds.rb` to create one `Workspace` and print its `api_token` to stdout for local use (supports quickstart.md's `$WORKSPACE_TOKEN`).

**Checkpoint**: Schema, models, auth seam, and shared frontend plumbing exist. No endpoint is implemented yet — every user story phase below adds its own controller action(s).

---

## Phase 3: User Story 1 - Register a new application (Priority: P1) 🎯 MVP

**Goal**: A developer can register a new application via the API and the UI, with name validation and per-workspace uniqueness enforced (spec User Story 1).

**Independent Test**: Submit a new application's name/description/environment and confirm it is created, persisted, and immediately retrievable, without relying on edit/archive/search.

### Tests for User Story 1

- [X] T012 [P] [US1] Request spec `backend/spec/requests/api/v1/applications_spec.rb` (`POST /api/v1/applications` section): 201 on valid input; 422 on duplicate name within the same workspace (case/whitespace-insensitive per FR-002); 422 on blank/whitespace-only/>100-char name; two different workspaces can both use the name "Storefront" (spec User Story 1, scenarios 1-4); 401 when `X-Workspace-Token` is missing.
- [X] T013 [P] [US1] Model spec `backend/spec/models/application_spec.rb` (create-time validations section): name presence, length 2..100, per-workspace case/whitespace-insensitive uniqueness, environment inclusion, description length ≤ 1000 (data-model.md).

### Implementation for User Story 1

- [X] T014 [US1] `Api::V1::ApplicationsController#create` in `backend/app/controllers/api/v1/applications_controller.rb` (new file): build an `Application` scoped to `Current.workspace`, render `201` with the Application object on success or `422 validation_failed` with field-level `details` on failure (contracts/applications-api.md).
- [X] T015 [US1] Add `post "applications", to: "api/v1/applications#create"` under the existing `namespace :api do namespace :v1 do` block in `backend/config/routes.rb`.
- [X] T016 [P] [US1] `createApplication` function in `frontend/src/lib/api/applications.ts` (new file): `POST /api/v1/applications` via the T010 http client, typed with `Application` from T009.
- [X] T017 [P] [US1] Zod schema `frontend/src/lib/schemas.ts` (extend existing file): `createApplicationSchema` requiring `name` (2–100 chars) and `environment` (enum `development`/`staging`/`production`), matching T006's rules exactly.
- [X] T018 [US1] Update `frontend/src/hooks/use-applications.ts`: `useCreateApplication` now calls `createApplication` from `frontend/src/lib/api/applications.ts` (T016) instead of `@/lib/mock-engine/api`; `useApplications`/list hook left as-is for this phase (Phase 4 converts it).
- [X] T019 [US1] Update `frontend/src/features/applications/create-application-dialog.tsx`: use the T017 schema, surface a server-side `422` field error (e.g. "name already in use") inline on the `name` field rather than only a generic toast.
- [X] T020 [P] [US1] Vitest test `frontend/src/features/applications/create-application-dialog.test.tsx`: submitting a duplicate name shows the field-level error returned by a mocked `createApplication` rejection.

**Checkpoint**: User Story 1 is independently complete, tested, and demoable — an application can be registered end to end.

---

## Phase 4: User Story 2 - View and search the list of applications (Priority: P2)

**Goal**: The applications list shows every application in the workspace, supports search/filter, and loads incrementally for infinite scroll (spec User Story 2; FR-005, FR-006, FR-006a).

**Independent Test**: Seed several applications (active/archived, multiple environments), confirm the list reflects them accurately, and that search/filter/scroll-to-load-more all behave correctly.

### Tests for User Story 2

- [X] T021 [P] [US2] Request spec `backend/spec/requests/api/v1/applications_spec.rb` (`GET /api/v1/applications` section): returns only the caller's workspace's applications; `q` does a case-insensitive partial name match; `status` filters (default `active`); `environment` filters exactly; `meta.next_cursor` is present and non-null when more than `limit` rows exist and `null` on the last page; an application from another workspace never appears (spec User Story 2 scenarios 1-4, FR-005).

### Implementation for User Story 2

- [X] T022 [US2] `Api::V1::ApplicationsController#index`: scope to `Current.workspace`, apply `q`/`status`/`environment` filters, cursor-paginate ordered by `(created_at, id)` with default `limit` 25 / max 100, render `{ data: [...], meta: { next_cursor, limit } }` (contracts/applications-api.md, research.md §3).
- [X] T023 [US2] Add `get "applications", to: "api/v1/applications#index"` in `backend/config/routes.rb`.
- [X] T024 [P] [US2] `listApplications` function in `frontend/src/lib/api/applications.ts`: `GET /api/v1/applications` accepting `{ q?, status?, environment?, cursor? }`, returning `{ data, meta }`.
- [X] T025 [US2] Convert `useApplications` in `frontend/src/hooks/use-applications.ts` to `useInfiniteQuery` (TanStack Query) calling `listApplications` (T024), `getNextPageParam` reading `meta.next_cursor`.
- [X] T026 [US2] Update `frontend/src/features/applications/applications-page.tsx`: render pages flattened into one list, trigger `fetchNextPage` on scroll-near-bottom (e.g. an `IntersectionObserver` sentinel row), wire the existing search input and status/environment filters to the hook's query params.
- [X] T027 [P] [US2] Vitest test `frontend/src/features/applications/applications-page.test.tsx`: empty search/filter result renders the empty state, not an error.
- [X] T028 [P] [US2] Playwright e2e `frontend/e2e/application-management.spec.ts` (new file, list section): create several applications, search narrows the list, filtering by status excludes archived.

**Checkpoint**: User Stories 1 and 2 both independently pass; together they are a usable register-and-find workflow.

---

## Phase 5: User Story 3 - View an application's details (Priority: P3)

**Goal**: Opening an application shows its full stored detail, and cross-workspace access is indistinguishable from "not found" (spec User Story 3; FR-007, FR-008, FR-016).

**Independent Test**: Create an application, open its detail view, confirm every field renders; request another workspace's application by ID and confirm an identical not-found response.

### Tests for User Story 3

- [X] T029 [P] [US3] Request spec (`GET /api/v1/applications/:id` section): 200 with every field for an application in the caller's workspace (active and archived); 404 with the same shape for a nonexistent ID and for an ID belonging to a different workspace (spec User Story 3 scenarios 1-3, FR-008, FR-016).

### Implementation for User Story 3

- [X] T030 [US3] `Api::V1::ApplicationsController#show`: `Current.workspace.applications.find(params[:id])`, rescuing `ActiveRecord::RecordNotFound` into the shared `404 not_found` response (contracts/applications-api.md).
- [X] T031 [US3] Add `get "applications/:id", to: "api/v1/applications#show"` in `backend/config/routes.rb`.
- [X] T032 [P] [US3] `getApplication(id)` function in `frontend/src/lib/api/applications.ts`.
- [X] T033 [US3] New `frontend/src/features/applications/application-detail-sheet.tsx`: a `Sheet` (reusing the existing shadcn/ui component, per DESIGN.md) showing name, description, environment, status (with the existing `EndpointStatusBadge`-style pattern adapted for Active/Archived), and created/updated timestamps; visually marks archived applications.
- [X] T034 [US3] Wire a row click in `frontend/src/features/applications/applications-page.tsx` to open the T033 detail sheet for that application's ID.

**Checkpoint**: User Stories 1-3 independently pass — register, find, and inspect are all complete.

---

## Phase 6: User Story 4 - Edit application details (Priority: P4)

**Goal**: An active application's name/description/environment can be corrected; archived applications reject edits until restored (spec User Story 4; FR-009, FR-010).

**Independent Test**: Create an application, change its editable fields, confirm persistence and that `updated_at` advances while `created_at`/`id` do not; confirm editing an archived application is rejected.

### Tests for User Story 4

- [X] T035 [P] [US4] Request spec (`PATCH /api/v1/applications/:id` section): 200 and persisted changes on valid edit; `updated_at` advances, `created_at`/`id` unchanged; 422 on a name collision with another *active* application; 422 (archived-specific error) when the target is archived; 404 for a foreign-workspace ID (spec User Story 4 scenarios 1-3, FR-008).
- [X] T036 [P] [US4] Model spec addition (update-time validations section): re-validation on update mirrors create (name/environment/description rules), and uniqueness check on update excludes the record's own current row.

### Implementation for User Story 4

- [X] T037 [US4] `Api::V1::ApplicationsController#update`: find within `Current.workspace` (404 as in T030); if `status == "archived"`, render `422` with `details.status: ["must be restored before editing"]` (FR-010) without touching the record; otherwise update permitted params and render `200`.
- [X] T038 [US4] Add `patch "applications/:id", to: "api/v1/applications#update"` in `backend/config/routes.rb`.
- [X] T039 [P] [US4] `updateApplication(id, patch)` function in `frontend/src/lib/api/applications.ts`.
- [X] T040 [US4] Add an edit form to `frontend/src/features/applications/application-detail-sheet.tsx` (T033): pre-filled with the current values, reusing the T017 validation schema, disabled with an explanatory message when `status === "archived"`.
- [X] T041 [US4] Add `useUpdateApplication` to `frontend/src/hooks/use-applications.ts`, invalidating the applications list/detail queries on success.

**Checkpoint**: User Stories 1-4 independently pass.

---

## Phase 7: User Story 5 - Archive and restore an application (Priority: P5)

**Goal**: An active application can be archived (excluded from default views, data retained) and later restored, with restore rejecting a name conflict outright (spec User Story 5; FR-011, FR-012, FR-013).

**Independent Test**: Archive an existing application, confirm it is excluded from the default/active list but fully retrievable; restore it and confirm it returns to the active list unchanged; attempt a conflicting restore and confirm rejection.

### Tests for User Story 5

- [X] T042 [P] [US5] Request spec (`POST .../archive` and `POST .../restore` sections): archive sets `status: "archived"` and `archived_at`; archiving an already-archived application returns `200` with `error.code: "already_archived"` and no data change (spec User Story 5 scenario 4); restore sets `status: "active"` and clears `archived_at`; restore is rejected with `422 validation_failed` when another active application now holds the name, with no change applied (scenario 3); both 404 for a foreign-workspace ID.
- [X] T043 [P] [US5] Model spec addition (state machine section): `#archive!` and `#restore!` set/clear `status`/`archived_at` correctly; `#restore!` re-runs the active-scoped uniqueness check and raises/returns a validation failure on conflict without persisting.

### Implementation for User Story 5

- [X] T044 [US5] Add `#archive!` and `#restore!` instance methods to `backend/app/models/application.rb` (data-model.md "State transitions"): `archive!` is a no-op returning `:already_archived` if already archived, otherwise sets `status`/`archived_at` and saves; `restore!` re-validates name uniqueness against *active* applications only (research.md's create/update note) before setting `status`/`archived_at` back.
- [X] T045 [US5] `Api::V1::ApplicationsController#archive` and `#restore` actions calling the T044 methods and rendering per contracts/applications-api.md (including the `already_archived` informational `200`).
- [X] T046 [US5] Add `post "applications/:id/archive", to: "api/v1/applications#archive"` and `post "applications/:id/restore", to: "api/v1/applications#restore"` in `backend/config/routes.rb`.
- [X] T047 [P] [US5] `archiveApplication(id)` and `restoreApplication(id)` functions in `frontend/src/lib/api/applications.ts`.
- [X] T048 [US5] Add archive/restore actions (buttons + confirmation) to `frontend/src/features/applications/application-detail-sheet.tsx` and a status filter control (Active/Archived) to `frontend/src/features/applications/applications-page.tsx`.
- [X] T049 [P] [US5] Playwright e2e addition to `frontend/e2e/application-management.spec.ts` (archive/restore section): archive an application, confirm it leaves the default list, restore it, confirm it reappears unchanged.

**Checkpoint**: All five user stories independently pass — the full feature is complete.

---

## Phase 8: Polish & Cross-Cutting Concerns

**Purpose**: Final repo-wide quality gates and documentation, per the constitution's Development Workflow & Quality Gates.

- [X] T050 [P] Run `bundle exec rubocop`, `bundle exec brakeman -q`, and `bundle exec bundle-audit check` from `backend/`; fix any finding touching new code.
- [X] T051 [P] Run `pnpm typecheck`, `pnpm lint`, `pnpm format:check`, and `pnpm test` from `frontend/`; fix any finding touching new/changed code.
- [X] T052 Update the root `README.md` "Project status" section: Application Management is implemented; everything else remains Phase 0/mock, per FR-017.
- [X] T053 Walk through every step of `quickstart.md` manually (or via its curl commands) against the running Docker Compose stack and confirm each still matches actual behavior.

---

## Dependencies & Execution Order

- **Phase 1 (Setup)** → **Phase 2 (Foundational)**: strictly sequential; Phase 2 blocks every user story.
- **User Stories (Phases 3-7)**: each is independently testable and deployable once Phase 2 is done. Recommended order follows spec priority (P1→P5) since each later story's UI builds on the previous story's components (e.g. US3's detail sheet is extended by US4 and US5) — but a team could reassign US3/US4/US5 to different people working in parallel once US1+US2 exist, since their backend actions touch disjoint controller methods and routes.
- **Phase 8 (Polish)**: after all user stories in scope are complete.
- Within every phase, **[P]**-marked tasks touch different files than any other incomplete task in that phase and can run in parallel; unmarked tasks either touch a file another task in the same phase also touches, or depend on one of those tasks' output (e.g. T014 needs T006's model before it can build an `Application`).

## Parallel Execution Examples

- **Phase 2**: T003 and T004 (different migration files) in parallel; then T005/T006 sequentially after their respective migrations; T007 (factories) in parallel with T008 once T005/T006 exist; T009/T010 (frontend) in parallel with all backend Phase 2 tasks.
- **Phase 3 (US1)**: T012 and T013 (tests, different spec files) in parallel; T016 and T017 (frontend, different files) in parallel once T009/T010 exist; T020 after T019.
- **Phase 7 (US5)**: T042 and T043 (tests) in parallel; T047 in parallel with T044/T045 (different files; T047 only needs the T010 http client, not the backend implementation, to be *written*, though its test — T049 — needs the backend running).

## Implementation Strategy

**MVP = Phase 1 + Phase 2 + Phase 3 (User Story 1)**: an authenticated workspace can register an application through the real API and UI. This matches spec.md's own framing of User Story 1 as the smallest slice that delivers real value.

**Incremental delivery**: ship Phase 3 (US1), then Phase 4 (US2) for a usable register-and-find loop, then Phases 5-7 (US3-US5) in priority order as time allows — each phase is a complete, independently demoable increment per its own Checkpoint above. Phase 8 (Polish) runs once after whichever phases are in scope for a given release.

## Phase 9: Convergence

- [ ] T054 [US2] Add an "Updated" column to the applications list in `frontend/src/features/applications/applications-page.tsx`, alongside the existing Created column, per US2/AC1 (partial)
- [ ] T055 [US3] Add a Vitest + React Testing Library test for `frontend/src/features/applications/application-detail-sheet.tsx` covering at least the archived-application edit-disabled state and a server validation error surfaced on save, per FR-018 (missing)
- [ ] T056 [US4] Add a model spec case to `backend/spec/models/application_spec.rb` proving that updating an existing application's `description`/`environment` without changing its `name` remains valid (does not spuriously fail self-uniqueness), per FR-009 (missing)
- [ ] T057 Extract the cursor-pagination helpers (`encode_cursor`, `apply_cursor`, `sanitize_like`, `clamp_limit`) out of `backend/app/controllers/api/v1/applications_controller.rb` into a small, reusable concern or PORO so the controller stays limited to orchestration and rendering, per Constitution Principle II (contradicts)
