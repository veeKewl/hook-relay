# Feature Specification — Phase 7 Production Readiness & Public Portfolio Deployment

**Feature Branch** — Current checkout `main`

**Created** — 2026-12-09

**Status** — Draft for planning

**Input** — Harden and verify the existing delivery platform in Phase 7A. In Phase 7B, prepare a low-cost HTTPS deployment and a safe, interactive portfolio demo. Public exposure requires the Phase 7A gates and the applicable Phase 7B safety checks to pass.

## Clarifications

### Session 2026-12-09

- Q: When the public demo launches, which real HookRelay services should be reachable from the public internet? → A: Expose the demo and application-key event publishing over public HTTPS. Require private operator access for all real management.
- Q: Who should be able to add new operators to the private HookRelay dashboard? → A: Deployment maintainers provision and revoke named operator accounts and memberships through a documented maintenance procedure.
- Q: How long should HookRelay recognize a repeated publish request after it accepts the original event? → A: Guarantee application-scoped duplicate protection for 90 days from original acceptance. Eligible event payloads expire after 30 days independently of that guarantee. After 90 days, callers must assume key reuse may create a new event.

## User Scenarios & Testing *(mandatory)*

### Phase 7A — Production Readiness

#### User Story 1 — Secure management, event publishing, and delivery (Priority P1)

As a workspace operator or integration developer, I can use HookRelay without exposing my workspace, credentials, or internal network.

**Why this priority** — A failure at any of these boundaries blocks public exposure.

**Independent Test** — Use the documented maintenance procedure to provision named operators in two workspaces and later revoke one operator while their session is active. Use two applications in one workspace, disposable credentials, and a stubbed outbound destination matrix. Exercise every protected route and attempt type, then inspect stored data and captured diagnostics.

**Acceptance Scenarios**

1. **Given** an operator account and workspace membership provisioned by a deployment maintainer, **when** the operator signs in through private access, uses their workspace, and signs out or has their account or membership revoked, **then** management works only through private access and during a valid session with current workspace membership. Account revocation invalidates all access on the next request, including from an existing session. Membership revocation denies access to the affected workspace on the next request. From the public internet, all real management routes are unreachable even with valid operator credentials. Attempts to access another workspace or exceed the operator's privileges are denied with no data or side effect. The authorization matrix includes every versioned read, write, export if present, aggregate, credential operation, and replay action.
2. **Given** an active application key, **when** the caller publishes, rotates the key, or uses a revoked key, **then** only authorized keys publish for their owning application. Application keys confer zero management privileges. The public build contains zero management credentials.
3. **Given** public HTTPS, prohibited destinations, DNS changes, redirects, a slow receiver, and an oversized response, **when** initial sends, retries, and replays run, **then** only verified public HTTPS peers receive requests, redirects are terminal, and time and diagnostic size limits hold. A receiver verifies the current timestamped signature and rejects tampered payloads under the documented signature contract.
4. **Given** expired sessions, disallowed origins, forged cross-site mutations, and concurrent requests at quota boundaries, **when** those requests arrive, **then** they are rejected safely, create no unauthorized or over-budget work, and leave credentials and sensitive values out of logs, errors, and unapproved response fields.

#### User Story 2 — Run production configuration predictably (Priority P1)

As a maintainer, I can start, upgrade, and stop HookRelay with production settings and diagnose failures without relying on development defaults.

**Why this priority** — Configuration mistakes can compromise secrets, exhaust capacity, or leave work stranded.

**Independent Test** — Start a disposable production-configured stack with fixture secrets. Remove a required secret, interrupt each dependency, exercise a populated migration, stop the API and worker under load, and simulate frontend API failures.

**Acceptance Scenarios**

1. **Given** valid deployment settings, **when** the stack starts, **then** liveness and readiness match their documented meanings, readiness waits for the prerequisites of the advertised capability, and dependency failures are reported at the appropriate boundary. Missing or unsafe required settings fail closed.
2. **Given** active requests and jobs, **when** shutdown begins, **then** new work stops being admitted or claimed by draining processes, and in-flight work completes or stays recoverable within documented deadlines. Configured concurrency, timeouts, and connection budgets prevent exhaustion during the declared operating workload.
3. **Given** a supported prior data snapshot, **when** migrations run and are rehearsed in reverse, **then** supported clients and retained data remain consistent. An incompatible rollback is blocked before it can discard history and the documented recovery path is usable.
4. **Given** a production frontend build, **when** an API request is slow, unavailable, denied, or returns unusable data, **then** users get usable loading and error states, recover where possible, and see no debug tools or traces. Critical flows remain usable on small and desktop screens and by keyboard.

#### User Story 3 — Deploy the production stack in isolation (Priority P1)

As a maintainer, I can operate a resource-bounded single-server stack without affecting other projects on my machine.

**Why this priority** — Deployment needs to be repeatable while local development stays usable.

**Independent Test** — Build the production images and boot them under a dedicated project name on a disposable host or isolated loopback bindings while another project owns port 3000. Recreate the services and examine exposed ports, resource limits, and retained state.

**Acceptance Scenarios**

1. **Given** separate development and production configurations, **when** the production stack starts, **then** the static frontend, API, worker, database, queue store, and HTTPS reverse proxy operate together. The only public application listener is the proxy on required HTTP/HTTPS ports. Data services, workers, and direct API or frontend container ports remain private.
2. **Given** service failure or recreation, **when** the deployment is restarted, **then** health checks and restart policies recover service and persistent database and queue storage survive. A failed migration blocks the affected rollout.
3. **Given** another local project uses common host ports, **when** production verification and teardown run, **then** HookRelay uses isolated names, networks, and volumes, configurable loopback test bindings, and project-scoped commands. Existing local Compose commands still work.

#### User Story 4 — Gate changes and release immutable builds (Priority P1)

As a maintainer, I can see what passed, publish an identifiable release, and restore the previous compatible release when deployment verification fails.

**Why this priority** — A repeatable release process protects against regressions and unreviewed changes.

**Independent Test** — Run the pull-request pipeline and a deployment rehearsal with disposable credentials and a deliberately failing health check.

**Acceptance Scenarios**

1. **Given** a pull request, **when** checks complete, **then** required checks include type checking, ESLint, formatting, frontend unit tests, frontend production build, RSpec, RuboCop, Brakeman, dependency audits, relevant browser and integration tests, and production image build verification. A failed required check blocks merge.
2. **Given** a protected release promotion, **when** the pipeline publishes or deploys, **then** the exact reviewed revision and immutable image identities are recorded. Credentials are scoped and protected. A failed verification stops promotion, reports the failed stage, and supports a tested rollback or documented recovery path. Automatic production deployment remains disabled until access and rollback have been verified and automation is authorized.

#### User Story 5 — Recover accepted delivery work after interruption (Priority P1)

As an application operator, I can account for every accepted event and its deliveries after restarts and dependency outages.

**Why this priority** — Publishers rely on accepted work being durable and on accurate delivery history.

**Independent Test** — Publish synthetic events to a controlled receiver, pause work at each durable handoff, and independently interrupt the API, worker, queue store, and database. Compare receiver observations with stored event, delivery, and attempt histories.

**Acceptance Scenarios**

1. **Given** committed events or retries with missing queue notifications, **when** services recover, **then** every due intent is rediscovered, no accepted event or delivery record disappears, and booked retry times are respected.
2. **Given** repeated HTTP 500, timeouts, duplicate jobs, competing workers, and a queue backlog, **when** processing resumes, **then** normal work stays within the configured attempt budget, a single logical delivery has zero overlapping sends, and stale workers cannot overwrite a newer result.
3. **Given** an interrupted send with an unrecorded response, **when** the recovery window closes, **then** the timeline shows the documented unknown outcome. A replacement or replay obeys existing send-ownership rules. A later authorized replay preserves the original outcome and logical delivery ID.

#### User Story 6 — Identify and diagnose operational failures (Priority P1)

As a maintainer, I can spot a service problem and follow it from an alert or health signal to the affected work.

**Why this priority** — Infrastructure failures and receiver failures require different action.

**Independent Test** — Inject API errors, a stopped worker, failed deliveries, a queued backlog, loss of database connectivity, and low storage in a disposable environment. Use the published runbook to identify each cause and find supporting evidence.

**Acceptance Scenarios**

1. **Given** normal and degraded operation, **when** the maintainer checks operational signals, **then** availability, error rate, dependency and worker health, queue depth and age, failure and retry counts, success rate, CPU, memory, and disk usage are visible with documented thresholds and actions.
2. **Given** a synthetic event and an induced delivery error, **when** the maintainer follows its correlation identifiers, **then** they can reconstruct admission, processing, retries, and final state without secrets or raw bodies. Tenant-visible monitoring retains its documented cohort definitions and exposes no infrastructure internals.

#### User Story 7 — Keep storage bounded and restore data (Priority P1)

As a maintainer, I can expire eligible data, protect pending deliveries, and recover from loss of the database host.

**Why this priority** — Unbounded growth and untested backups are release risks for a small server.

**Independent Test** — Use aged synthetic records, pending work, replayable failures, and repeated cleanup runs. Retry equivalent and conflicting publishes before and after payload expiry and at the 90-day boundary. Create a protected off-host backup and restore it onto a fresh isolated stack.

**Acceptance Scenarios**

1. **Given** records older than their policy, **when** cleanup runs twice or restarts halfway, **then** eligible data is removed in bounded batches and protected work stays valid. Expired diagnostics or replay material produce the documented unavailable or ineligible state without misleading history.
2. **Given** an accepted publish with an idempotency key whose eligible payload has expired, **when** an authorized publisher repeats the request before the 90-day protection expires, **then** an equivalent request returns the original event ID and creates no new event or delivery. A different event type or payload for the same application and key returns HTTP 409. Repeating the request does not extend the window or restore payload history.
3. **Given** a missing database host, **when** the maintainer uses a recent off-host backup and separately protected recovery keys, **then** the restored stack meets the documented recovery targets, preserves ownership and protected records at the restore point, and recovers eligible work. Restore validation cannot send retained payloads to real destinations.

### Phase 7B — Public Portfolio Deployment

#### User Story 8 — Explore a safe public demo (Priority P1)

As a portfolio reviewer, I can open a populated dashboard without an account and see how a webhook failure is diagnosed and recovered.

**Why this priority** — A reviewer can evaluate the workflow without credentials or external setup.

**Independent Test** — In two fresh anonymous browser sessions, walk through the tour, capture requests, inspect resulting state, and exercise reset and quota boundaries.

**Acceptance Scenarios**

1. **Given** a fresh visit, **when** the reviewer opens the dashboard, **then** they see synthetic applications, endpoints, subscriptions, delivery history, and statistics with persistent simulation labels.
2. **Given** the seeded workspace, **when** the visitor publishes a synthetic event, selects a controlled failure, observes automatic retries, and replays a terminal failure, **then** the timeline and monitoring reflect the simulated results, including bounded synthetic request and response previews. A recovery scenario also shows a successful automatic retry.
3. **Given** two anonymous sessions and private production data, **when** one visitor reaches a limit, edits demo state, submits an arbitrary destination, or resets with work pending, **then** no real outbound work occurs, no credentials or real records are exposed, and only that visitor's simulated state is affected. Reset returns the visitor to a known fixture with stale work cleared.

#### User Story 9 — Select and prepare affordable HTTPS hosting (Priority P1)

As the project owner, I can approve a suitable host using measured resource needs, current eligibility, and a monthly cost estimate.

**Why this priority** — Public availability depends on real capacity and acceptable operating cost.

**Independent Test** — Compare a candidate free VM with at least one viable alternative or a documented lack of a second qualifying option. Reproduce capacity checks locally under the candidate's resource limits and inspect the deployment guide independently of cloud access.

**Acceptance Scenarios**

1. **Given** current published terms and locally measured resource use, **when** a candidate is evaluated, **then** the decision records account and home-region eligibility, capacity and reclamation risks, architecture, storage, backups, outbound traffic, registry and hostname costs, actual capacity verification status, and an itemized monthly estimate.
2. **Given** valid owner approval, account access, capacity, and a usable hostname, **when** deployment is authorized, **then** the operator can follow the guide to run the complete stack behind trusted HTTPS without buying a domain. If any prerequisite is unavailable, the locally verifiable work is complete and the release record names the outstanding dependencies.

#### User Story 10 — Explain the product and its engineering decisions (Priority P1)

As a reviewer or integration developer, I can understand the architecture and follow working examples that match the released behavior.

**Why this priority** — Documentation is part of both the integration experience and the portfolio.

**Independent Test** — Use a clean checkout and an isolated environment to follow setup, tests, the demo tour, and integration examples. Compare route and signature documentation to observed responses.

**Acceptance Scenarios**

1. **Given** the repository README and supporting documents, **when** a new reader explores them, **then** they can identify implemented capabilities, follow local and Docker setup, understand the delivery lifecycle and security boundaries, reach the demo if live, and recognize known limitations from accurate text and screenshots.
2. **Given** a disposable integration, **when** the reader follows the documented cURL and Ruby or TypeScript examples, **then** they can register and subscribe an endpoint through private management with an operator credential, publish with the application credential, verify a signed delivery, and interpret idempotency, retry and replay, versioning, and representative errors.

#### User Story 11 — Verify capacity and user-facing performance (Priority P1)

As the release owner, I can establish a reproducible operating envelope before promising what a small host can support.

**Why this priority** — Capacity affects reliability, cost, and the credibility of public claims.

**Independent Test** — Run the published workload in isolation using synthetic data and controlled receivers, with the chosen host's CPU, memory, and storage constraints.

**Acceptance Scenarios**

1. **Given** representative and burst workloads, **when** the benchmark runs, **then** it records accepted events per second, concurrent sends, delivery latency, backlog depth and drain time, expensive query behavior, memory, CPU, disk, and worker concurrency, including near-limit valid payloads and larger dashboard datasets.
2. **Given** a resource bottleneck or a missed target, **when** the owner applies a scoped optimization or revises the supported envelope, **then** the benchmark is repeated under comparable conditions and the release evidence records the actual result and any unmet gate. No load-test requests reach real external webhook services.

#### User Story 12 — Verify and authorize the release (Priority P1)

As the release owner, I can decide whether to expose the service publicly using evidence tied to the exact release candidate.

**Why this priority** — A working demo alone cannot establish operational or security readiness.

**Independent Test** — Assemble a release record from a production-equivalent rehearsal. Mark a required result missing or failing, and verify the release remains blocked. Separately verify the approved live candidate when infrastructure is available.

**Acceptance Scenarios**

1. **Given** a production candidate, **when** Phase 7A is reviewed, **then** passing tests, scan disposition, access and outbound controls, capacity evidence, and successful deployment, restore, and rollback rehearsals are recorded before the candidate is eligible for public exposure.
2. **Given** approved production access, **when** the exact release candidate is verified while public access remains gated, **then** the real API and worker are healthy, database and queue ports are private, and an authorized synthetic webhook reaches an approved HTTPS receiver with independently verified signature and matching history. Open anonymous access only after the security and demo gates pass. From outside the private operator boundary, confirm HTTPS, the full anonymous demo flow, publishing with a valid application key, rejection without a valid key, and denial of management access even with an authorized operator session. Close or roll back a failed launch.
3. **Given** a blocker, including unavailable account, capacity, credential, or authorized receiver, **when** the release record is reviewed, **then** it states the exact unverified gate and the evidence still needed. The project claims readiness or successful deployment only for gates actually verified.

### Edge Cases

- A user is removed while a management tab or replay confirmation is open. Reauthorize on use, deny the action without exposing the selection, and retain the original audit history.
- A rotated key is revoked during a duplicate publish, or a signing secret changes during a booked retry. Reapply current access before returning idempotent results and preserve existing attempt and secret-rotation behavior.
- DNS fails or changes, DNS returns mixed public and prohibited answers, IPv4 is encoded as IPv6, a TLS certificate is invalid, or a receiver redirects. Send only to a verified eligible peer over valid TLS and surface a bounded failure reason when the request cannot safely proceed.
- A request lacks a content length, arrives slowly, or exceeds its body or quota budget under concurrent requests. Apply bounded processing and reject over-limit work before persistence or admission.
- A caller loses a publish acknowledgment, an outage occurs after a retry is committed, or two workers act on the same item. Preserve the accepted record and due time, enforce send ownership, and distinguish an unknown receiver outcome from a proven failure.
- Cleanup races with dispatch, replay admission, a repeated publish, or restore. Recheck eligibility before removal, preserve protected work and unexpired duplicate protection, and keep restored sends paused until reconciliation and explicit operator enablement.
- A restore point predates a receiver acknowledgment. Document potential duplicates and reconcile before resuming; receivers use the documented stable identifier for deduplication.
- A demo resets during a simulated retry, browser storage is unavailable, or a visitor uses an old deep link. Return to a usable seeded state, keep simulation labeling, and prevent stale work from reappearing.
- A target architecture cannot run an image, provider capacity disappears, or free quotas are insufficient. Treat the candidate as unverified or unsuitable, preserve local evidence, and keep spending and public launch gated.

## Requirements *(mandatory)*

### Functional Requirements

#### Phase 7A — Security and abuse prevention

- **FR-001** — Require individual, revocable operator authentication for production management before public exposure. Limit the initial release to named operators. Only deployment maintainers can provision and revoke operator accounts and workspace memberships, using a documented maintenance procedure that records who changed access, what changed, and when. The procedure covers first-account setup and recovery after credential compromise. Require private operator access for the real dashboard, sign-in and session endpoints, all management API routes across supported versions, and operational interfaces. Require a valid operator session to use authenticated management functions. Enforce bounded session lifetime, logout, account and membership revocation on the next request, and session renewal on authentication or privilege change. Remove the interim shared-token path from production authentication and verify legacy tokens and development fixtures are rejected there. Keep administrative access operator-only with explicit privilege checks and attributable audit records. *(US1, US12)*
- **FR-002** — Authorize every protected action at the boundary using the authenticated principal, workspace membership, and resource/application ownership. Cover list/detail, search, nested relationships, writes, credential lifecycle, test publishing, retry settings, analytics and all historical API versions, plus queued work. Deny missing or revoked credentials with 401 and unauthorized resource access with 403 or 404 under the versioned contract. A foreign request cannot leak record existence, counts, metadata, or create side effects. Keep workspace membership independent from machine publishing credentials. *(US1)*
- **FR-003** — Preserve high-entropy, salted-hash-only application keys, reveal-once issuance, and revocation. Document and verify create, switch, and revoke rotation. Derive external publish scope solely from the key, require the application to be eligible, and retain application-scoped idempotency. Authorize dashboard test publishes separately and audit sensitive mutations with actor, workspace, scoped target, time, and outcome. *(US1, US5, US10)*
- **FR-004** — Restrict cross-origin access and trusted hosts to explicit production settings. Verify origin and cross-site request protections for the chosen authentication flow. If cookies carry sessions, require Secure, HttpOnly, appropriate SameSite behavior, and CSRF defenses on state-changing requests. Do not ship production tokens in browser build inputs or artifacts. *(US1, US2, US4)*
- **FR-005** — Route every real outbound webhook through the existing shared safety boundary, including first sends, automatic retries, interruption recovery, and manual replays. Enforce public HTTPS, verified TLS host identity, validated DNS/address selection and actual connected peer, and denial of prohibited IPv4 and IPv6 ranges including private, loopback, link-local, reserved, and metadata destinations. Reject unsafe schemes and embedded credentials. Disable automatic redirects and unchecked proxies. Enforce DNS, connect, and total deadlines and bounded response reads and diagnostics. Disable development receiver allowances in production. *(US1, US5, US12)*
- **FR-006** — Preserve timestamped HMAC-SHA256 signing over the documented exact request bytes and metadata rules. Fail closed for missing usable signing secrets. Store usable signing secrets encrypted at rest, restrict decrypt access to the delivery path, and support authorized rotation and separately protected key recovery. Redact credentials, signature values, sensitive headers and URL components, raw receiver content, and publisher payloads from logs, exceptions, diagnostics, and traces. Retain authorized event payload visibility only where the product contract allows it. *(US1, US6, US7, US10)*
- **FR-007** — Enforce documented limits at ingress and for authorized principals. Cover general API and authentication attempts, event ingestion, payload/body size, application and workspace usage, endpoint creation and fan-out, scheduled retries, manual replay, bulk actions, job concurrency, and outstanding work and storage budgets. Keep the 256 KiB publish-body ceiling and existing retry and replay contract limits unless a compatible change is documented. Make shared quota admission consistent under concurrency and across production processes. Preserve admitted work on limiter failure, and refuse new work safely where an unavailable enforcement dependency prevents checking a required limit. Verify exact-limit acceptance, over-limit refusal, and useful error or retry guidance without leaking other tenants' usage. *(US1, US2, US5, US11)*
- **FR-008** — Keep a reviewed inventory of routes, credentials, sensitive operations, and outbound paths. Run static analysis, dependency vulnerability scans, and automated positive and negative security tests. Record owners, disposition, and evidence for findings. A documented exception requires explicit review and justification. Every unresolved production-blocking finding bars public exposure. *(US1, US4, US12)*

#### Phase 7A — Production configuration, infrastructure, and release pipeline

- **FR-009** — Require complete production secrets and explicit connection settings at launch. Document delivery-signing encryption key recovery, safe rotation, trusted proxy and host settings, request deadlines, safe exception responses, database pools, and a total connection budget covering web, worker, dispatch recovery, and maintenance. Provide minimal liveness and internal readiness that distinguishes dependencies and worker state. A recoverable queue outage must preserve the documented durable publish behavior when the database and required admission controls are healthy. *(US2, US5, US6)*
- **FR-010** — Configure bounded worker concurrency, shutdown and restart handling, queue connection and memory limits, and queue persistence suitable for a single host. Drain safely within documented grace periods. Keep durable work discoverable independent of queue state. Review slow queries and production indexes for dispatch, history, reporting and retention. Verify migration order and preconditions against fresh and populated data, rehearse safe rollback, and document a recovery procedure when an earlier release cannot read the new data safely. *(US2, US3, US5, US7, US11)*
- **FR-011** — Produce an optimized static frontend with environment-specific public API settings, usable error boundaries, and loading, failure, denied-access and retry states. Serve appropriate transport, content and framing protections. Keep development tools, fixtures in real mode, and embedded secrets out of the production experience. Verify critical flows against the project's WCAG 2.1 AA baseline, keyboard use, responsive layouts, and accessible delivery status indicators. *(US2, US3, US8)*
- **FR-012** — Provide a separate production Docker Compose configuration for the static React frontend, Rails API, Sidekiq worker, PostgreSQL, Redis, and Caddy with HTTPS, using the existing stack. A different deployment model requires a documented repository-backed reason. Use optimized production images and multiple build stages where useful, non-root runtime where practical, health checks, restart policies, persistent private database and queue volumes, deployment-injected secrets, and a measured small-host resource budget. Verify Linux ARM64 and AMD64 where feasible and require build and boot verification on the selected architecture. *(US3, US9)*
- **FR-013** — Preserve development Compose and its opt-in local receiver. Scope production project names, volumes, networks, and lifecycle commands to HookRelay. Local production rehearsals use configurable loopback bindings and avoid port 3000 by default. Only the reverse proxy exposes application HTTP/HTTPS ports in production. Expose the anonymous demo and application-key event ingestion on public HTTPS. Deny public routing to private management and operational endpoints. Keep host administration restricted separately and exclude broad Docker cleanup from instructions. *(US3, US12)*
- **FR-014** — Extend GitHub Actions to enforce all PR checks in US4, with representative integrated and browser regression coverage. Test API changes with request specs and relevant service/model specs, frontend logic with unit/component tests, and critical flows with browser tests. Automated suites stub outbound webhooks. Production image validation uses disposable secrets and checks artifacts for embedded credentials. *(US4, US12)*
- **FR-015** — Prepare a protected release workflow that builds, publishes, and promotes immutable versioned image identities tied to the source revision. Use least-privilege credentials and protected deployment approval, prevent secret exposure in outputs or logs, record deployment health and failures, and retain exact rollback artifacts and migration compatibility instructions. Keep automatic production deployments disabled until access and rollback have been verified and separately authorized. *(US4, US12)*

#### Phase 7A — Reliability, observability, and data lifecycle

- **FR-016** — Keep committed events, fan-out records, attempts, retry due times, and replay receipts durable across API and application restart, worker crash, temporary queue failure, and database interruption. Keep durable acceptance before acknowledgment and outbound dispatch asynchronous. Keep publish retries idempotent, preserve prior outcomes, prevent duplicate scheduling and overlapping sends, and enforce bounded recovery and stale-owner fencing. Record unknown outcomes when receiver processing cannot be established and retain existing replay eligibility. Document at-least-once semantics and receiver-side deduplication, including the difference between an accepted event, a recorded successful delivery, and an ambiguous receiver outcome. *(US5, US10, US12)*
- **FR-017** — Exercise the failure checks in US5 with controlled faults at publication, dispatch, retry booking, and completion. Include persisted but unenqueued work, worker loss before and after send authorization, a time-limited receiver, repeated HTTP 500, concurrent jobs and duplicate execution, interrupted scheduling, and backlog drain. Capture time, IDs, booked retries, attempts, receiver observations, and discrepancies using synthetic data. Automated tests must never send real outbound webhooks. *(US5, US11, US12)*
- **FR-018** — Provide maintainers with lightweight private access to API availability and error rates, database connectivity, worker availability and failed jobs, queue depth and age, retry backlog, delivery failures and success rate, CPU, memory, disk use, and persistent storage. Document how to collect each signal, its healthy range, the threshold for action, and the first response. Keep tenant delivery analytics scoped and retain existing denominators and history definitions. *(US6, US12)*
- **FR-019** — Correlate admission, dispatch, retry, and completion with structured records containing request, workspace, application, endpoint, event, delivery, attempt, and outcome identifiers where available. Expose actionable safe failure reasons and keep operational logs bounded. Provide a troubleshooting guide covering auth, unhealthy dependencies, worker and queue stalls, failures, low disk, backup or restore failures, and rollout verification. *(US2, US5, US6, US7)*
- **FR-020** — Define configurable retention for event payloads, delivery records, attempts, HTTP diagnostic data, and audit records. Use bounded, restartable scheduled cleanup with documented cutoffs and dependency rules. Protect data needed by queued, processing, scheduled, unresolved, or admitted replay work. Retain payloads for the documented replay window and preserve replay receipts as documented. Guarantee application-scoped publish deduplication until 90 days after original acceptance, independent of the 30-day default for eligible payloads. Keep only the information needed to return the original event ID and detect equivalent and conflicting reuse after payload expiry. Equivalent reuse creates no new work, conflicting reuse returns HTTP 409, and neither extends the protection period. Document that reuse at or after expiry can be accepted as a new publish. Preserve supported response contracts and version any breaking response change needed to represent an expired payload. Clearly indicate expired payloads, replay eligibility, and any effect of retention on analytics. Apply hard storage or admission limits when a protected backlog prevents cleanup from reclaiming capacity. *(US1, US6, US7)*
- **FR-021** — Document scheduled PostgreSQL backup, backup age monitoring, encrypted and access-controlled off-host storage, finite backup retention, and recovery of the keys required to read restored records. Practice a timed restore to an isolated environment. Keep outbound sends paused while validating integrity, tenant ownership, schema compatibility and delivery work. Define the reconciliation and reactivation steps and record any loss window and duplicate risk. *(US7, US12)*

#### Phase 7B — Demo, hosting, documentation, and verification

- **FR-022** — Provide an anonymous landing dashboard with synthetic applications, endpoints, subscriptions, events, deliveries, and analytics. Reuse the existing dashboard components and applicable workflow rules. Label simulation in the dashboard and all relevant details. Support a synthetic publish, inspectable synthetic request/response previews, controlled successes and HTTP failures, automatic retry and recovery, replay after exhaustion, and updated history and statistics. Keep shortened demo timing explicit wherever it differs from production timing. *(US8, US10, US12)*
- **FR-023** — Isolate each demo visitor's mutations from other visitors and from real user data, credentials, destinations, publish paths, and worker queues. Prohibit anonymous outbound webhook sends, unrestricted destination registration, and real credential issuance. Make activity and retained demo state bounded. Provide a visible reset to a known fixture that cancels or invalidates outstanding simulated work. Ensure the demo remains usable with a recoverable state if persistence fails. *(US8, US12)*
- **FR-024** — Evaluate a single-server free-tier option first, including Oracle Cloud Always Free if current terms and measured capacity fit. Record official terms with date, home-region and account restrictions, live capacity check status, architecture compatibility, availability and reclamation risk, and itemized compute, storage, off-host backup, egress, registry and hostname costs. Use a no-paid-domain HTTPS option and avoid paid resources by default. Record a fallback and its constraints if the free option is unavailable. Provide a production guide with secure configuration and hostname, verification, and rollback steps. Cloud provisioning and real deployment require explicit approval and authorized account access. *(US3, US9, US11, US12)*
- **FR-025** — Update the public README with product overview, implemented features, stack, components and architecture diagram, delivery lifecycle, retries and replay, local and Docker setup, tests, security architecture, production overview, demo access, synthetic screenshots, and known limitations. Keep public claims consistent with the release record. Publish versioned API documentation from actual routes, including operator and application authentication, endpoint registration and subscriptions, event publication, signing verification, retry and replay, and errors. Document the 90-day publish idempotency guarantee, the response when the original payload has expired, and the consequences of reusing a key after expiry. Verify runnable cURL and Ruby or TypeScript examples using disposable credentials. *(US8, US10, US12)*
- **FR-026** — Maintain architecture decisions documenting the rationale, alternatives, and consequences for the Rails modular monolith, PostgreSQL persistence, Sidekiq processing, durable event dispatch, at-least-once semantics, signing, outbound destination safety, and deployment topology. Cover a new authentication or demo boundary if it changes a significant architecture decision. *(US1, US3, US5, US8, US10)*
- **FR-027** — Benchmark in a safe local or isolated environment with a controlled receiver, a representative and burst profile, near-limit payloads, large and deep-history reporting datasets, and the candidate VM's resource budget. Record exact release/configuration, hardware limits, workload, warm-up, duration, sample counts, timing percentiles, errors, queue drain, connection utilization and resource use. Report actual observations, query bottlenecks, scoped optimizations, and comparable retest results. Confirm capacity and performance gates before selecting hosting and opening public access. *(US9, US11, US12)*
- **FR-028** — Define a release checklist and evidence record for the exact revision. Gate Phase 7A on core end-to-end flows and all automated suites, security review, tenant isolation, signing, retry and replay, outbound safety, secret handling, private data ports, deployability, backups and tested restoration, capacity evidence, and tested migration and rollback. Gate public exposure on passing Phase 7A, verified demo isolation, accurate docs, CI/CD and live production health, and one explicitly authorized real signed webhook with matching receiver and HookRelay evidence. Verify anonymous HTTPS, the demo, key-authenticated public publishing, and the private management boundary from outside at launch. An unavailable cloud prerequisite leaves the corresponding live gate open, with completed local evidence and a named blocker. *(US4, US7, US8, US9, US10, US11, US12)*

#### Required release evidence

| Gate | Evidence required |
| --- | --- |
| Phase 7A — Core behavior and access | Passing regression results for operator provisioning and revocation, application and endpoint lifecycle, subscriptions, key lifecycle, publish and idempotency, signing and verification, retries, replay, and analytics. Include an authorization inventory with results for operator, application, foreign and anonymous principals. |
| Phase 7A — Safety and delivery recovery | Reviewed scan reports and dispositions, production egress and redaction test results, quota and artifact checks, and receiver/timeline comparisons for the failure matrix. Record zero open production-blocking findings. |
| Phase 7A — Operability | Green CI and production image checks, a supported capacity envelope, health and port inspection, a deployment and migration rehearsal, timed off-host restore from storage that survives loss of the source host, rollback rehearsal, and a troubleshooting walkthrough. A same-host restore is rehearsal evidence only. |
| Phase 7B — Private production verification | Owner authorization, exact image and revision identities, verified hosting allowance and capacity, a trusted HTTPS hostname with public access still gated, live API and worker health, private data ports, smoke results, off-host restore evidence if still pending, and an authorized real signed webhook with matching receipt and history. Record live rollback verification before launch. |
| Phase 7B — Public release | Passing anonymous demo isolation, abuse and reset tests for the deployed candidate, verified production-accurate documentation, and an external smoke run for HTTPS, the full demo, key-authenticated publishing, and denial of public requests to real management at launch. Record each gate as passed, failed or unverified with its evidence, timestamp and owner. |

#### Scope boundaries and compatibility

- Preserve the existing modular monolith, strict frontend data boundaries, dashboard design, versioned REST contracts, application/endpoint/subscription lifecycle, and Phase 5/6 delivery identifiers and semantics. Preserve existing client integrations or introduce an explicit new version for a breaking contract change. The interim workspace credential is a development/test compatibility concern and has no production role.
- Review legacy authorization response shapes during the route inventory. Some older collection filters currently return an empty list for foreign or unknown resource IDs. The production route set must uphold the constitution's explicit denial requirement. If a corrected contract is breaking, introduce a versioned replacement and document how existing callers migrate and unsafe access is closed.
- Kubernetes, microservices, new brokers, billing or payments, multi-region operation, enterprise identity features, expensive observability, unnecessary cloud dependencies, and unrelated redesigns are out of scope. Adopt an additional authentication framework only with a documented need and constitutional approval where required.
- Phase 7B preparation can proceed locally alongside Phase 7A. When an independent backup target is unavailable, record the locally verified Phase 7A checks and leave the off-host restore criterion pending. Local preparation can continue. The owner can separately authorize a gated rehearsal with an independent backup target. Phase 7A completion and public exposure require passing off-host restore evidence. This spec defines deliverables for implementation and release work.

### Key Entities

- **Operator identity, session, and membership** — Named accounts and explicit workspace memberships provisioned and revoked by deployment maintainers. Sessions identify the operator and management requests check current access.
- **Workspace, application, and application key** — Existing ownership hierarchy and publish-only integration credential. Quotas and audit records identify the applicable scope.
- **Endpoint, subscription, and signing secret** — Existing subscription and destination configuration, with authorized secret rotation and current attempt signing.
- **Event, logical delivery, attempt, and replay receipt** — Durable accepted data, delivery intent, retry schedule, outcomes, and audit history. Existing identifiers persist through retry and replay.
- **Publish idempotency record** — An application-scoped publish key, original event reference, acceptance and expiry times, and enough information to distinguish equivalent from conflicting requests after the payload expires.
- **Retention policy and backup record** — Lifetimes, protection rules, backup timestamp, restore evidence, and key access requirements.
- **Demo session and fixture** — Synthetic visitor-scoped state, controlled outcomes, limits, and reset lifecycle.
- **Release evidence record** — Candidate revision and artifact identities, gate results, approvals, scan dispositions, benchmark and recovery results, and unresolved blockers.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001** — All routes and protected actions in the reviewed inventory have authorization coverage. Tests observe zero cross-workspace or unauthorized application disclosures or mutations and zero production management credentials in public artifacts. Every revoked operator account is denied on the next management request, and every removed membership is denied on the next request to that workspace. *(US1)*
- **SC-002** — Across first sends, retries, and replays, the destination test matrix records zero requests to blocked or redirect targets. A controlled receiver verifies every valid test signature and rejects all tampered bodies. Security review records zero unresolved production-blocking findings. *(US1, US12)*
- **SC-003** — A fresh install and a populated upgrade each reach documented readiness. A forced bad release exercises verified rollback or the documented compatibility recovery path. External inspection reaches only the intended public demo and application-key ingestion surfaces. It reaches zero real management, operational, or data service endpoints. Every required merge check passes for the candidate. *(US2, US3, US4, US12)*
- **SC-004** — In the outage drill, all ten sampled committed deliveries retain their event, delivery and due-work records and resume processing within two minutes after dependencies are healthy. Concurrent and duplicate execution tests record zero overlapping sends for a logical delivery and no excess attempts. Every ambiguous result uses the documented unknown state. *(US5)*
- **SC-005** — From the troubleshooting guide, a maintainer can identify each injected fault in US6 and trace the affected synthetic delivery within 15 minutes. Detailed operational signals are available only to explicitly authorized maintainers. An ordinary operator with a valid private session cannot retrieve them. Service probes receive minimal status only. *(US6)*
- **SC-006** — Two consecutive cleanup runs, including one resumed after interruption, remove all eligible fixture data without losing protected work. Every equivalent repeat before the 90-day cutoff returns the original event ID and creates zero new events or deliveries, including after payload expiry. Every conflicting repeat within that window returns HTTP 409. A timed restore of an off-host backup loses at most 24 hours of committed data under the stated backup assumptions and restores validated service within two hours of starting recovery. *(US7)*
- **SC-007** — At least four of five first-time walkthrough participants complete publish, failure inspection, recovery by retry or replay, and reset within five minutes using the public instructions. Automated two-session checks observe zero demo-to-production writes or real sends and zero visitor-to-visitor state leakage. *(US8, US10)*
- **SC-008** — On the declared candidate resource budget and representative workload, at least 95% of valid publishes complete in one second, at least 95% of sampled immediately eligible initial deliveries begin within 10 seconds under steady load, and at least 19 of 20 reads of each large-data dashboard view render in two seconds. The documented burst drains within two minutes of load returning to the steady profile. Record measured throughput, resource headroom and all misses. *(US9, US11)*
- **SC-009** — One clean-checkout walkthrough verifies both published integration example formats and the README setup and demo instructions. The hosting decision includes one itemized monthly estimate and a dated basis for every eligibility assumption. *(US9, US10)*
- **SC-010** — Phase 7B completion requires a trusted HTTPS hostname, one complete anonymous demo walkthrough from outside the deployment, one authorized real production send with a matching independently verified signature and delivery record, and passing production health and rollback checks. Missing evidence leaves the corresponding requirement open. *(US12)*

## Assumptions

- Initial real management access is limited to named, maintainer-provisioned operators using private operator access. Ordinary members retain existing within-workspace management behavior where allowed. Deployment and infrastructure administration stay privileged. Public signup, dashboard invitations and membership administration, and broader role administration are outside the initial release.
- Proposed planning defaults are 30 days for event payloads and replay eligibility, 90 days for delivery and attempt metadata, up to 7 days for approved redacted HTTP diagnostic detail, and 180 days for audit records. Keep raw receiver bodies out of production diagnostics. Publish the 90-day idempotency guarantee and the reporting window. Retain protected work beyond normal expiration. Validate sizing and record evidence for any changes to configurable retention defaults.
- For a small single-host deployment, assume daily encrypted off-host backups, at least seven daily recovery points subject to capacity and policy, a 24-hour recovery point objective when backups are healthy, and a two-hour recovery time objective from the start of a practiced restore. Alert on missed backups and disclose single-host downtime.
- Initial verification targets in SC-004 through SC-008 are proposed thresholds, with workload sizing to be recorded before benchmarking. Start the performance baseline at five accepted events per second for ten minutes with up to two subscriber destinations per event and a 30-second burst at twice that rate. Include a large fixture of 10,000 deliveries and 30,000 attempts, including concentrated replay histories. Record release-owner approval and rationale for any change to thresholds or workload.
- Provide at least a default success, transient failure followed by success, and exhausted failure followed by an eligible replay in the demo. Keep simulation mutable state private to the visitor or browser session, with a visible reset, finite lifetime, and documented limits.
- Treat OCI as a candidate. Oracle's published Always Free terms reviewed on 2026-12-09 list up to 2 Ampere A1 OCPUs and 12 GB of RAM for an Always Free tenancy, 200 GB of block storage, and 10 TB per month of outbound transfer. Home-region capacity and idle reclamation affect availability. Recheck terms and account-specific quotas before selection. Verify backup allowance, architecture fit, and any billable resources separately. A USD 0 operating target depends on remaining within the verified allowances. [Oracle Always Free resources](https://docs.oracle.com/en-us/iaas/Content/FreeTier/freetier_topic-Always_Free_Resources.htm)
- The owner supplies approved deployment access, an eligible host, a usable hostname and an approved real webhook receiver before live verification. All locally verifiable gates use synthetic data, stubbed automated outbound traffic, and a controlled isolated receiver for manual operational rehearsals.

## Repository Baseline

This baseline distinguishes features visible in the current source and tests from checks still required for this release. The repository review used the checkout at `90ca145`. Phase 6's recorded results are historical verification evidence.

| Area | Implemented or evidenced in the checkout | Phase 7 action or gap |
| --- | --- | --- |
| Management and publishing | Applications support registration, editing, searching, archive and restore. Endpoints support lifecycle management, signing-secret rotation, subscriptions and supported event types. External publishing uses independently revocable, salted-hash application keys. Request tests cover management, publishing, and ownership boundaries. | Management still compares a shared workspace token against the stored token value. The browser client reads `VITE_WORKSPACE_TOKEN`. There is no individual operator/session flow. Replace this production path and verify all protected versions. [Routes](../../backend/config/routes.rb) · [Workspace authentication](../../backend/app/controllers/concerns/authenticates_workspace.rb) · [Application keys](../../backend/app/models/application_api_key.rb) · [Browser client](../../frontend/src/lib/api/http-client.ts) |
| Outbound transport and signing | The shared sender uses Ruby's Net::HTTP. It resolves and pins a permitted address, checks the connected peer, verifies HTTPS identity, rejects redirects, bounds time and legacy response capture, and has destination-safety regression tests. Signing uses an encrypted usable per-endpoint secret. | Verify every send path and production encryption configuration. Keep redacted diagnostics, with synthetic detail for the demo. [Sender](../../backend/app/services/deliveries/safe_request_client.rb) · [Destination policy](../../backend/app/lib/destination_safety.rb) · [Sender tests](../../backend/spec/services/deliveries/safe_request_client_spec.rb) · [Endpoint secrets](../../backend/app/models/webhook_endpoint.rb) |
| Delivery, replay, and analytics | Accepted events and delivery intents are durable. Sidekiq workers and a sweeper support dispatch recovery, capped retry with backoff, manual and bulk replay, attempt history, Failed Deliveries, and Overview analytics. Existing versioned reads preserve earlier delivery-cycle behavior. Phase 6 records controlled receiver, outage, migration and monitoring verification. | Repeat release rehearsals with production settings, verify broader fault coverage and operating limits, and preserve the historical contracts. [Delivery job](../../backend/app/jobs/delivery_job.rb) · [Sweeper](../../backend/app/services/deliveries/sweeper.rb) · [Phase 6 decisions](../005-reliable-delivery/research.md) · [Phase 6 verification](../005-reliable-delivery/quickstart.md#implementation-verification--2026-12-09) |
| Abuse and operational controls | Rack::Attack applies in-memory IP throttles with a separate read budget. Event ingestion enforces a 256 KiB body cap. Phase 6 bounds retry and replay. Existing health returns basic liveness, and production Rails config has SSL assumptions and tagged request logging. | Add production-wide and tenant-aware limits, actionable readiness and operational telemetry, protected scheduled retention, and off-host backup and tested restore procedures. [Rate limiting](../../backend/config/initializers/rack_attack.rb) · [Publish body limit](../../backend/app/middleware/event_publish_body.rb) · [Health](../../backend/app/controllers/api/v1/health_controller.rb) · [Rails production settings](../../backend/config/environments/production.rb) |
| Build, CI, and portfolio | Development Compose includes API, worker, frontend, database and queue store, with a local receiver behind an opt-in profile. A multi-stage non-root Rails Dockerfile exists. CI runs frontend type, lint, format, test, build and audit checks plus backend RSpec, lint and scans. Browser CI starts an API without a delivery worker. A mock engine and Settings mock state exist alongside real dashboard features. | Add and verify the separate production stack, static frontend packaging, proxy, release pipeline, integrated worker verification, and a coherent isolated public demo. [Development Compose](../../compose.yaml) · [Rails Dockerfile](../../backend/Dockerfile) · [CI workflow](../../.github/workflows/ci.yml) · [Browser tests](../../frontend/e2e/) · [Mock engine](../../frontend/src/lib/mock-engine/) |
| Project history | The constitution, engineering guidelines, product description, README architecture notes, design guidance, and five previous Spec Kit feature directories provide project context. The product document still describes a scaffold, and parts of the README reflect earlier delivery and signing behavior. | Use the current source, existing contracts, and release evidence to update public documentation during implementation. [Constitution](../../.specify/memory/constitution.md) · [Engineering guidelines](../../AGENTS.md) · [Product](../../PRODUCT.md) · [README](../../README.md) · [Earlier specs](../) |
