# Engineering guidelines for AI-assisted development

These guidelines apply to any AI-assisted contribution to HookRelay — Claude,
Spec Kit workflows, or any other agent. They exist to keep the codebase
maintainable as features are added incrementally.

## Code quality

- Write code for the next engineer to read, not just for it to work. Favor
  clarity over cleverness.
- Keep functions and components small and focused on one responsibility.
- Don't add abstractions (base classes, generic helpers, config layers)
  until there are at least two concrete use cases that need them.
- Match the conventions already established in the surrounding code before
  introducing a new pattern.

## Type safety

- The frontend runs in TypeScript strict mode. Do not weaken `tsconfig`
  settings or add `any`/`as any` to work around type errors — fix the
  underlying type instead.
- Validate data at system boundaries (API responses, form input) with Zod
  schemas rather than trusting shapes implicitly.

## Frontend organization

- Organize by feature (`src/features/<feature>/`) rather than by technical
  layer once a feature grows beyond a page or two. Shared, cross-feature
  code lives in `src/components`, `src/hooks`, and `src/lib`.
- TanStack Query owns server state. Zustand is reserved for client-only
  state that is genuinely shared across components (e.g. UI state like an
  open sidebar) — never duplicate server state into a Zustand store.
- Co-locate a feature's components, hooks, and API calls.

## Backend organization

- Keep controllers thin: parameter handling, authorization, and rendering
  a response. Business logic belongs in models, service objects, or plain
  Ruby objects under `app/`, not in controllers.
- Background work (webhook delivery, retries) belongs in Sidekiq jobs, not
  inline in request/response cycles.
- Routes are namespaced under `/api/v1`. Breaking API changes get a new
  version namespace rather than mutating the existing one.

## Automated testing

- New backend behavior needs a request spec (and model/service specs where
  logic lives outside controllers). Use FactoryBot for test data.
- **Never make real outbound HTTP requests in tests.** WebMock is
  configured to disable real network connections in the test environment;
  stub webhook delivery requests explicitly.
- New frontend components and hooks that contain logic (not pure
  presentation) get a Vitest + React Testing Library test. Critical user
  flows get a Playwright end-to-end test.

## Security

- Never commit secrets, credentials, or `.env` files — only `.env.example`
  with placeholder values.
- Treat all externally supplied data (webhook payloads, endpoint URLs,
  user input) as untrusted. Validate and sanitize at the boundary.
- Run Brakeman and bundler-audit before considering backend work done;
  address findings rather than suppressing them without justification.
- Outbound webhook requests must enforce timeouts and must not be able to
  reach internal/private network ranges (SSRF protection) once delivery
  logic is implemented.

## Dependency management

- Keep tooling installs and configuration scoped to HookRelay. Use the
  frontend's local `node_modules` and the backend's local Bundler path
  (`backend/.bundle/gems`). Do not install tooling globally or change
  user-wide or system-wide settings for this repository.
- Prefer stable, actively maintained, open-source dependencies that do not
  require a paid subscription.
- Avoid prerelease, beta, or experimental package versions.
- Commit lockfiles (`pnpm-lock.yaml`, `Gemfile.lock`) with every dependency
  change.
- Don't add a dependency for something the standard library or an existing
  dependency already does.

## Incremental feature development

- Build features in small, reviewable increments. Don't implement a full
  feature set in one change when it can be sequenced.
- Don't implement functionality that hasn't been scoped yet (e.g. don't
  add authentication, billing, or notifications speculatively).
- Prefer extending an existing pattern over introducing a parallel one for
  the same concern.

## Preserving conventions

- Match existing naming, file structure, and formatting conventions
  (ESLint/Prettier on the frontend, RuboCop Rails Omakase on the backend)
  rather than introducing a competing style.
- Don't reformat or refactor unrelated code as a side effect of an
  unrelated change.

## Documenting architectural decisions

- When a change introduces or changes an architectural decision (a new
  data flow, a new background job pattern, a new external integration),
  record the "why" in the PR description or a short note in the relevant
  README, not only in code comments.
- Keep this file and the root `README.md` up to date as the project's
  actual structure and status change.
