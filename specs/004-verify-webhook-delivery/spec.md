# Feature Specification: Phase 5 Event Ingestion & Asynchronous Webhook Delivery

**Feature Branch** — Current checkout `main`

**Created** — 2026-12-07

**Status** — Draft for review

**Input** — Verify and complete authenticated event publishing, durable asynchronous webhook delivery, and inspection of actual delivery outcomes.

## Clarifications

### Session 2026-12-07

- Q: If a worker stops reporting progress and HookRelay cannot confirm that it has stopped sending, what should happen when the recovery window ends? → A: Mark the delivery Failed with an unknown outcome and authorize no replacement send.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Publish an event safely (Priority P1)

An application developer publishes a supported event and receives its identifier after HookRelay has stored it. They can repeat a submission after an uncertain response without duplicating the event.

**Why this priority** — Publishers need a reliable acceptance response and a way to recover from an interrupted request.

**Independent Test** — Publish through the existing application-authenticated route while a controlled destination withholds its response. Verify acceptance and the stored event independently of the delivery outcome.

**Acceptance Scenarios**

1. **Given** an active application key and a supported event with an object payload, **when** the developer publishes it, **then** HookRelay returns HTTP 202 with a unique event ID after durable acceptance and before any destination response is needed.
2. **Given** missing, invalid, or revoked credentials, **when** the caller publishes, **then** HookRelay returns the same HTTP 401 error shape without persisting anything. A valid key for an archived application receives HTTP 403. An application identifier supplied by the caller never changes the credential-derived application.
3. **Given** malformed JSON, **when** the request arrives, **then** it returns HTTP 400. Valid JSON with a missing or invalid event type, missing or non-object data, or invalid key returns HTTP 422. An oversized body returns HTTP 413, including when the request supplies no content length. Rejected requests create no event or delivery.
4. **Given** simultaneous submissions with the same application and idempotency key, **when** their type and data match, **then** all successful responses reference the original event. A different type or data returns HTTP 409 once the winning submission is committed. The same key is independent in another application.

### User Story 2 - Deliver to eligible subscribers and recover from interruptions (Priority P1)

An application owner expects an accepted event to reach all eligible subscribers, with durable work recovery if the queue or a worker goes down.

**Why this priority** — An acceptance response must correspond to durable, inspectable work.

**Independent Test** — Publish against matching, nonmatching, disabled, archived, and foreign endpoints. Interrupt queue handoff or worker execution and inspect the resulting delivery records and controlled receiver counts.

**Acceptance Scenarios**

1. **Given** several endpoints and subscriptions, **when** an event is accepted, **then** only active, matching endpoints in the publishing application receive one logical delivery each. An event with no eligible subscriber is still accepted with zero deliveries.
2. **Given** a queue outage or a restart after storage and before enqueue, **when** background processing resumes, **then** committed pending deliveries are discovered and processed without republishing. A rolled-back publication leaves no partial event, delivery, or dispatchable work.
3. **Given** duplicate jobs, concurrent workers, or a worker that pauses and resumes, **when** jobs compete for the same delivery, **then** only the authorized processing owner can send, active sends do not overlap, and stale results cannot overwrite a newer outcome. Duplicate work after a terminal outcome sends nothing.
4. **Given** a crashed worker whose attempt did not record an outcome, **when** recovery runs, **then** the interrupted attempt is recorded with an unknown outcome and the existing one-recovery-attempt cap is enforced. Recovery can send only after HookRelay confirms the previous worker can no longer send. If the recovery window expires without that confirmation, or the recovery attempt itself is interrupted, the delivery ends in Failed with an unknown outcome and no replacement send. An already-authorized original attempt may still reach the receiver if it paused at the final write boundary. If the first request reached the receiver before the crash, an authorized recovery request may repeat it using the same delivery ID.
5. **Given** a later endpoint URL, subscription, or status change, **when** someone inspects the event, **then** previously matched deliveries retain their selected endpoint and historical destination. Matching new events uses current eligibility.

### User Story 3 - Receive, verify, and diagnose an actual webhook (Priority P1)

A receiver verifies that a webhook came from HookRelay. An application operator can tell whether the destination accepted it and why a delivery failed.

**Why this priority** — Authentication and accurate diagnostics let developers trust and troubleshoot delivery.

**Independent Test** — Use a controlled receiver or a transport stub with known outcomes. Check the body, signature, response status, timing, and recorded failure reason.

**Acceptance Scenarios**

1. **Given** a usable signing secret and an allowed destination, **when** a worker sends a webhook, **then** it sends a signed HTTP POST with the event ID, type, and data in the JSON body, plus stable event and delivery IDs, attempt number, timestamp, and signature version in request metadata.
2. **Given** a signed request, **when** the receiver verifies the original bytes and timestamp with the current secret, **then** a fresh valid request passes and an altered body, altered timestamp, expired timestamp, or wrong secret fails. A delivery that signs after a rotation uses the new secret. A legacy endpoint without a usable secret fails with a rotation-required reason without sending.
3. **Given** a 2xx, 3xx, 4xx, or 5xx response, **when** processing ends, **then** HookRelay records the actual response code and duration. Only 2xx becomes Delivered. A redirect is failed without following it.
4. **Given** a network timeout, connection failure, malformed response, or blocked destination, **when** processing ends, **then** the attempt has a specific safe failure category and any actual measurements available. With no valid response status, the status field stays absent. A recorded failure causes no further attempt.
5. **Given** a destination disallowed in production, including one that becomes unsafe after registration or resolves to an unsafe IPv6 destination, **when** a worker attempts delivery, **then** no connection to the unsafe address occurs and an actionable failure is recorded.

### User Story 4 - Publish and inspect delivery in the dashboard (Priority P1)

An authorized workspace operator publishes a test event from Events and inspects its real delivery outcome in Events or Deliveries.

**Why this priority** — The dashboard is where operators confirm delivery and investigate failures.

**Independent Test** — Publish through the dashboard and hold the controlled destination response until the delivery is visible as pending or processing. Return a known status and check that open views update without reloading.

**Acceptance Scenarios**

1. **Given** an authenticated dashboard operator with an eligible application, **when** the operator publishes a valid test event, **then** the dashboard confirms event acceptance, shows the persisted payload and associated deliveries, and uses the same publishing and delivery rules as external publication.
2. **Given** a real delivery whose outcome is pending, **when** processing finishes, **then** open views displaying that delivery update to the persisted status without a manual refresh. Delivery details show attempts, response code if present, duration, and the safe failure reason through the versioned delivery history API.
3. **Given** an empty collection, validation failure, or failed data request, **when** the operator uses the relevant page, **then** the interface presents the appropriate loading, empty, success, or error state. Acceptance never appears as delivery success.
4. **Given** a workspace operator using another workspace's application, event, endpoint, or delivery identifier, **when** they request publication or history, **then** they cannot access or affect the foreign record. Switching applications does not expose records outside the selected filter.

### User Story 5 - Prove delivery to a local and an external receiver (Priority P1)

A developer can reproduce an end-to-end delivery in development, and a reviewer can inspect evidence that an actual public receiver got the same event shown in the dashboard.

**Why this priority** — Correlating receiver evidence with the dashboard verifies the complete lifecycle.

**Independent Test** — Repeat the setup with the controlled local receiver and, separately, with the operator-supplied Webhook.site destination using synthetic data.

**Acceptance Scenarios**

1. **Given** a development application that supports `task.completed` and a subscribed endpoint, **when** a synthetic event is published to the configured local receiver, **then** the receiver captures the request, verifies its signature using a disposable secret, and returns a controllable response visible in the dashboard. The local exception is disabled outside development.
2. **Given** the operator-supplied Webhook.site URL registered as an ordinary subscribed endpoint and configured to return 2xx, **when** a synthetic `task.completed` event is published, **then** the receiver captures the signed request and the request's event and delivery IDs match the stored event, successful attempt, and Delivered dashboard result. Record those IDs, verification outcome, and observed HTTP status as manual acceptance evidence without sharing credentials, the inspection URL, or personal data.

### Edge Cases

- An empty JSON object is valid event data. Missing data, null, arrays, and scalars are invalid, including empty arrays and strings. Nested JSON objects and arrays inside the data object are allowed.
- Reordered JSON object properties do not change idempotency equivalence. Array order is meaningful. A replay uses the original fan-out even if current subscriptions differ.
- A subscription removed or an endpoint disabled, archived, or deleted before matching is excluded. A later edit or archive does not rewrite historical records. There is no new endpoint deletion workflow in this phase.
- A queue submission can fail after the database commit or succeed before a worker loses the job. Duplicate dispatch is harmless and undispatched accepted work is recoverable.
- If a worker stops after a receiver accepts a request and before the outcome is recorded, receiver-side deduplication uses the logical delivery ID. The dashboard labels interrupted outcomes as unknown and never infers success.
- A valid HTTPS URL may resolve differently by send time. Failed or uncertain validation blocks the connection. A mixed DNS answer may only be used if the connection is restricted to a verified public address.
- Receiver-controlled diagnostics and destination URLs can contain sensitive data. Dashboard history and logs expose bounded, safe values and never persist raw response bodies or sensitive headers.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001** — The existing versioned external publish route, `POST /api/v1/events`, MUST use the existing application bearer key and derive application identity solely from it. The existing workspace-authorized test-publish flow MUST scope the selected application to the authorized workspace. Neither flow may let callers impersonate another application. Application keys do not grant dashboard history access.
- **FR-002** — Both publish flows MUST validate JSON shape, required fields, supported event type, actual request size, and any idempotency key before creating records. The existing event catalog MUST include `task.completed` while each application's configured supported types remain authoritative. Existing catalog entries remain available.
- **FR-003** — Both publish flows MUST retain the established success and structured error envelopes. Newly accepted and equivalent repeated submissions return 202. Malformed requests return 400, missing or invalid authentication returns 401, archived applications return 403, inaccessible resource IDs return 404, idempotency conflicts return 409, oversized requests return 413, and invalid event fields return 422.
- **FR-004** — An optional `Idempotency-Key` MUST be scoped to the application across both publish paths. Within that application one nonempty key maps durably to one immutable event. A formally equivalent submission returns the original event and deliveries. A conflicting submission changes nothing. An omitted key allows independent submissions. Uniqueness MUST hold under concurrent writes, independent of which path or credential submits them.
- **FR-005** — Acceptance MUST atomically persist the event and the complete set of matching logical deliveries, with an application-owned unique event ID and submission time. Eligibility is evaluated using a consistent view at matching time. No downstream response or queue availability is required for acceptance once durable persistence succeeds.
- **FR-006** — Durable constraints MUST enforce unique event and delivery IDs, unique subscriptions per endpoint and event type, one logical delivery per event and endpoint, and one attempt per delivery and attempt number. Events, endpoints, and deliveries MUST agree on application ownership. Attempts inherit ownership from their delivery. Under concurrent writes invalid references or cross-application associations cannot commit. Endpoint lifecycle changes cannot orphan historical deliveries.
- **FR-007** — HookRelay MUST use its existing durable storage and background processing infrastructure. Dispatch MUST discover committed pending work even if handoff fails, a job disappears, or a process restarts. Rolled-back work is never dispatchable. No new broker or runtime service is required.
- **FR-008** — Only one attempt may own a logical delivery at a time. Attempt creation, state changes, and recorded outcomes MUST remain consistent under duplicate jobs, concurrent claims, interrupted workers, and delayed completions. Recovery MUST prevent a displaced worker from initiating or continuing a concurrent send. A late result cannot replace an authoritative outcome.
- **FR-009** — Deliveries transition Pending → Processing → Delivered or Failed. Background job default retries MUST be explicitly constrained so they cannot create extra outbound attempts. The initial attempt is the only ordinary attempt. Existing bounded operational recovery permits at most one additional attempt solely for an interrupted worker whose outcome was never recorded. Start recovery when an attempt meets the documented staleness threshold. Allow the recovery send only if HookRelay confirms within the documented, finite recovery window that the previous worker can no longer initiate or continue a send. If the window expires without confirmation, or the recovery attempt is interrupted, close the delivery and unfinished attempt with an actionable unknown-outcome failure and authorize no replacement send. Deadline processing MUST stay independent of Redis calls. If an authorized worker pauses after its final pre-write check, whether its original request reaches the receiver remains unknown. Late writes or completions cannot authorize another attempt or change the terminal result. Document at-least-once execution and receiver deduplication in the dashboard and integration docs.
- **FR-010** — Before any send, the shared outbound safety boundary MUST enforce public HTTPS and validate both DNS results and the actual connection target, with normal hostname and TLS certificate verification. It MUST block unsafe schemes and non-public destinations, including loopback, private, link-local, reserved, multicast, and cloud-metadata addresses for IPv4 and IPv6, including alternate representations. Rebinding or routing through an unchecked proxy or fallback address MUST NOT bypass the boundary. Automatic redirects are disabled. Explicit development configuration may allow only a controlled receiver host and port and MUST have no effect in production.
- **FR-011** — An eligible send MUST POST one JSON object containing `event_id`, `type`, and `data` to the captured destination with stable event and delivery IDs, attempt number, and send timestamp in the existing metadata headers. Adding the event ID to the body MUST preserve the existing header values, type and data fields, and published signature algorithm. Connections and the full operation, including resolution and response reading, MUST be bounded by documented deadlines.
- **FR-012** — HookRelay MUST use the active endpoint signing secret at signing time and produce an HMAC-SHA256 signature over the timestamp, a literal period, and the exact outbound body bytes. Existing `v1` signature headers and one-time secret reveal on creation or rotation remain the contract. No usable secret means a visible failure before network activity. Receiver documentation MUST cover version validation, constant-time signature comparison, freshness, and stable delivery-ID deduplication.
- **FR-013** — Each delivery MUST expose its ID, event, endpoint, safe historical destination, status, and creation and last-update time. Its last-update time advances when its status or current attempt changes. Each attempt MUST record attempt number, actual outcome, start and completion time, request time if sent, actual valid HTTP status when received, elapsed duration when measurable, and a bounded, safe failure category or detail. Outcome and time fields MUST distinguish active, rejected before send, failed after a send, interrupted, and delivered attempts.
- **FR-014** — Background failures and outcomes MUST be visible in structured operational records keyed by application, endpoint, event, delivery, and attempt. HookRelay-managed credentials, signing secrets, sensitive transport headers, and untrusted raw error strings MUST be excluded from logs and the new delivery history API. Logs and delivery diagnostics MUST omit publisher payloads. The authorized Events API and UI intentionally expose the submitted JSON, which may contain publisher-supplied secrets. Publishers are responsible for choosing what their event data contains. The dashboard MUST use a versioned, redacted delivery history representation that omits sensitive URL components and raw receiver content, including for historical attempts. New attempts MUST stop storing raw receiver content at the Phase 5 cutover, when legacy raw-history routes are retired.
- **FR-015** — The existing Events and Deliveries pages MUST consume validated, persisted responses using the established server-state layer and component styling. They MUST display event details, JSON, associated deliveries, real response codes, statuses, and attempts. Open views showing unfinished deliveries MUST refresh automatically and show processing and terminal states with text. Unrelated demo and unfinished pages remain outside this scope.
- **FR-016** — A controlled, opt-in local receiver MUST support signed request capture, signature verification, and predictable response codes. Automated backend tests MUST stub outbound HTTP. Automated browser tests MUST use controlled stubs for the outbound delivery path. Local receiver smoke testing runs separately as an opt-in development exercise. The external smoke test is manual, uses an operator-configured destination, and sends synthetic data only.
- **FR-017** — Release verification MUST cover API authentication and authorization, workspace and application isolation, request bounds and shape, sequential and concurrent idempotency, subscription eligibility and zero matches, persistence constraints and transitions, queue failure and recovery, worker interruption and concurrent claims, actual HTTP outcome mapping, signature verification and rotation, outbound safety, dashboard publishing and refresh, and Phase 3 and 4 regressions. Apply the constitution's existing test and security gates.
- **FR-018** — Configurable retry policies, scheduled backoff, manual or bulk replay, a product dead-letter queue, advanced analytics, alerting, billing, and new authentication schemes are out of scope.

### Key Entities

- **Application and workspace** — Existing authorization boundaries. A publishing credential identifies one application. A dashboard credential authorizes access within its workspace.
- **Event** — Immutable publication with an application, unique ID, type, payload, acceptance time, and optional application-scoped idempotency key.
- **Endpoint and subscription** — Existing per-application destination and event-type match, with endpoint status and signing-secret lifecycle.
- **Logical delivery** — A single event-to-endpoint association with durable dispatch state, a destination snapshot, a stable ID, and lifecycle timestamps.
- **Delivery attempt** — One processing run for a logical delivery, with an attempt number, actual outcome, timing, and safe diagnostics. A rejected or interrupted attempt may lack a response or a request time.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001** — An eligible publish with three matching endpoints gives the caller one accepted event ID and creates three logical deliveries while a controlled receiver keeps its response blocked. An eligible publish with no matches creates one event and zero deliveries.
- **SC-002** — Ten concurrent equivalent submissions within one application produce one event ID and one delivery per matched endpoint. Concurrent conflicting submissions for that key produce one accepted event and a conflict for each different request.
- **SC-003** — A batch of ten deliveries accepted during a queue outage retains every event and matching delivery after a restart. All ten reach the controlled receiver within two minutes of processing being restored on a healthy development stack.
- **SC-004** — Concurrent-job and paused-worker tests record zero overlapping sends for one logical delivery. Normal outcomes require one attempt or fewer if work has yet to start. Interrupted cases never exceed two attempts or lose their recorded history. When stopped-worker confirmation remains unavailable through the documented deadline, the test observes Failed with an unknown outcome, zero replacement sends, and no change from a late completion, including when the original worker paused at the final write boundary.
- **SC-005** — Every case in the production destination-safety test matrix reaches zero prohibited connection targets. Every redirect case reaches zero redirect targets. Tests show zero HookRelay-managed credential or signing-secret values in redacted delivery history or operational logs. A synthetic publisher-supplied value remains visible only as authorized event data and is absent from logs and delivery diagnostics.
- **SC-006** — A controlled receiver verifies a fresh signed request using the published instructions and rejects each tampered, stale, wrong-version, and wrong-secret case. The dashboard reports the same HTTP code as the controlled receiver for each tested valid response, with an actionable reason on failure.
- **SC-007** — In a foreground dashboard session on a healthy development stack, open views showing a delivery reflect its persisted terminal outcome within five seconds without a reload.
- **SC-008** — One manually published synthetic `task.completed` event is visible at the configured public inspection destination with the same event and delivery IDs as the dashboard, a verifiable timestamped signature, and a matching recorded response status.
- **SC-009** — The relevant automated feature and existing Phase 3 and 4 regression suites pass with outbound webhook sends stubbed.

## Assumptions

- The checked-in [003 specification](../003-event-ingestion-delivery/spec.md) and its contracts describe the existing Phase 5 baseline. Repository inspection found working paths in source for application-key publishing, workspace-authorized history and test publishing, durable background dispatch, encrypted signing secrets, an opt-in local receiver, and real Events and Deliveries pages. The catalog lacks `task.completed`, the outbound event ID is header-only, and only delivery detail currently polls. Validation, recovery, and outbound protection require acceptance evidence. The 003 artifacts remain the historical baseline for the follow-up.
- Existing authorization, including the interim workspace credential, remains the integration boundary. The backend stays within the existing Rails, PostgreSQL, Sidekiq, and Redis stack and uses the project's shared outbound HTTP client. The existing pending-delivery scan is the starting point for reviewing durability. Dashboard server state stays in TanStack Query.
- Keep the existing 256 KiB incoming request body limit, 5-second connection deadline, 10-second total outbound deadline, and five-minute receiver freshness guidance. Use a default maximum of 255 bytes for a supplied nonempty idempotency key and retain keys for the lifetime of the associated event. The follow-up does not introduce receiver-configurable limits.
- Preserve the captured destination for existing deliveries and use the signing secret current at signing time. The one bounded recovery attempt preserves the existing interrupted-worker behavior, with duplicate external effects possible when the first outcome was never recorded. The normal completed failure path ends after the initial attempt.
- The external inspection URL is provided by the operator at test time. External acceptance depends on the receiver being available and the development worker being able to reach it. No external smoke test is performed as part of writing this specification.
