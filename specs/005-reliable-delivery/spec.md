# Feature Specification: Phase 6 — Reliable Delivery, Automatic Retries, Manual Replay & Monitoring

**Feature Branch** — Current checkout `main`

**Created** — 2026-12-08

**Status** — Draft for review

**Input** — Extend the existing signed delivery pipeline with durable automatic retries, configurable retry policies, authorized replay, complete attempt history, and monitoring based on real delivery data.

## Clarifications

### Session 2026-12-08

- Q: If a delivery is marked Failed because HookRelay could not verify that the previous worker had stopped, should an operator be able to replay it once HookRelay later verifies that the earlier attempt can no longer send? → A: Allow a newly confirmed manual replay once HookRelay verifies that the earlier attempt can no longer send. Keep the original attempt outcome unknown.
- Q: If a bulk replay request is interrupted after only some selected deliveries are queued, what should happen when the operator resubmits the same confirmation? → A: Return the recorded item results and resume unfinished items from the original selection after rechecking eligibility.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Recover from temporary endpoint failures (Priority: P1)

An application operator expects temporary receiver failures to recover without republishing the event.

**Why this priority** — A brief endpoint outage or rate limit should not require operator intervention.

**Independent Test** — Publish to a controlled endpoint. Supply known responses, a deterministic clock, and a controlled jitter draw. Compare attempted sends and recorded due times with the effective policy.

**Acceptance Scenarios**

1. **Given** a default-policy delivery, **when** the receiver returns HTTP 503 twice and then HTTP 200, **then** the timeline shows one initial attempt and two automatic retries with successive due times. The delivery becomes Delivered and no more sends occur.
2. **Given** HTTP 408, 429, or 5xx, or a recognized temporary connection, timeout, or DNS failure, **when** a budget remains, **then** one retry is recorded and no send starts before its due time. For HTTP 429 and 503, a valid Retry-After delays dispatch within the configured cap.
3. **Given** HTTP 400, a redirect, or a safety or signing failure, **when** the attempt finishes, **then** it is terminally Failed with a reason. A 2xx result becomes Delivered on that attempt.
4. **Given** repeated retryable failures, **when** the attempt cap is reached or automatic retries are disabled for that delivery, **then** the delivery becomes terminally Failed with the applicable reason and no next retry.

### User Story 2 - Manage retry policies (Priority: P1)

A workspace operator sets an application default and can inherit it or replace it for a particular endpoint.

**Why this priority** — Operators need predictable limits while accommodating different receivers.

**Independent Test** — Save an application default and endpoint override, inspect their effective values, publish before and after an edit, and compare each delivery's attempt budget and delay rules.

**Acceptance Scenarios**

1. **Given** endpoints with and without overrides, **when** the operator changes the application default, **then** inherited endpoint settings show the new effective policy. An overridden endpoint retains its own values. Removing its override restores inheritance.
2. **Given** a delivery already recorded with a retry due, **when** an operator edits or disables retries in settings, **then** its policy and due time remain fixed. Newly created deliveries use the updated policy.
3. **Given** invalid values or a request from a foreign workspace or publish-only credential, **when** a settings change is submitted, **then** the change is rejected and the previously saved configuration remains effective.

### User Story 3 - Replay a failed delivery (Priority: P1)

An authorized operator confirms a replay after correcting a receiver or configuration problem, then follows its progress.

**Why this priority** — Operators can recover an individual failure without publishing a new event or contacting unrelated subscribers.

**Independent Test** — Use a terminally failed delivery, confirm its event and endpoint, submit the same replay twice, and inspect the request audit, receiver capture, and timeline.

**Acceptance Scenarios**

1. **Given** a replayable failed delivery, **when** the operator confirms the original event and current target, **then** one replay is accepted for asynchronous processing. The timeline shows its initiator, queued time, manual origin, and outcome. The receiver sees the original event and delivery IDs and event data.
2. **Given** a duplicated submission, an already queued or active attempt, or a foreign delivery ID, **when** a replay is requested, **then** a repeat of the same accepted request returns its original receipt, overlapping work is rejected, and an inaccessible target is denied without disclosing its details.
3. **Given** a URL change since the original delivery, **when** the operator reviews replay, **then** the dialog identifies the change even if the safe origins match. The operator must acknowledge the new target. If the destination changes again before send, the replay ends without sending and requires fresh confirmation.
4. **Given** an endpoint with a rotated secret, **when** replay signs, **then** it uses the current secret. A disabled, archived, missing, or unsafe endpoint is blocked. A delivery with unresolved send ownership remains ineligible even if it is marked Failed.
5. **Given** a delivery marked Failed with an unknown outcome because prior send ownership could not be resolved, **when** HookRelay later verifies that the earlier attempt can no longer send, **then** the operator can submit a fresh replay confirmation. The original attempt retains its unknown outcome and no automatic retry is queued.
6. **Given** an eligible manual replay, **when** it finishes, **then** its result becomes the effective delivery outcome. A failed replay keeps the original history and can be replayed again subject to eligibility and limits.

### User Story 4 - Inspect the complete attempt history (Priority: P1)

An operator opens a delivery from Events or Deliveries and can see what ran, why it failed, and what is scheduled.

**Why this priority** — A conclusive timeline lets operators diagnose the receiver and decide whether to wait or intervene.

**Independent Test** — Open an existing delivery with historical attempts and a fixture with active, scheduled, and replayed attempts. Compare the displayed timeline with persisted evidence.

**Acceptance Scenarios**

1. **Given** a delivery with multiple attempts, **when** the operator opens its timeline and inspects an individual attempt, **then** attempts appear in numbered chronological order with origins, timing, status, and safe diagnostics. Missing measurements are labeled unavailable.
2. **Given** an open view of unfinished work, **when** processing schedules a retry, starts a send, or records a final result, **then** the current state and due time update automatically and agree across views.
3. **Given** an interrupted attempt or hostile receiver-supplied content, **when** its details are viewed, **then** uncertainty is explicit and only bounded, sanitized diagnostic data appear.

### User Story 5 - Triage failed deliveries and replay a batch (Priority: P1)

An operator searches the existing Failed Deliveries page, investigates real failures, and can confirm replay of a limited set.

**Why this priority** — Operators need to find affected events quickly and recover them without accidental mass sends.

**Independent Test** — Seed failures across two workspaces and unrelated active deliveries. Exercise each filter and confirm a batch with eligible and newly ineligible items.

**Acceptance Scenarios**

1. **Given** persisted failures across applications and endpoints, **when** the operator searches by delivery or event ID and combines application, endpoint, event-type, status, and date filters, **then** only matching authorized records appear with reasons, attempt counts, and links to event and endpoint details.
2. **Given** a valid selection, **when** the operator confirms bulk replay, **then** eligible items queue once each, changed or ineligible items report an individual reason, and an oversized or unauthorized request queues no work.
3. **Given** a bulk replay stopped after recording some item results, **when** an authorized operator resubmits the same confirmation, **then** recorded item results are returned unchanged and only unfinished items from the original selection are evaluated. A previously accepted item is never queued again by that confirmation.
4. **Given** an accepted replay, **when** it is queued, processing, successful, or failed, **then** the operator can track it from the failure view or the resulting delivery link. Loading, empty, error, and successful action states are distinct.

### User Story 6 - Monitor real delivery activity (Priority: P1)

A workspace operator uses Overview to see delivery health and identify slow or failing endpoints.

**Why this priority** — Operational decisions depend on persisted results rather than simulated traffic.

**Independent Test** — Seed a known set of deliveries and measured attempts across two date ranges, applications, endpoints, and workspaces. Compare cards, charts, and summaries against hand-calculated results.

**Acceptance Scenarios**

1. **Given** real activity, **when** application, endpoint, or date filters change, **then** totals, success rate, pending retries, response time, delivery volume, failure trends, and endpoint summaries reflect the same authorized selection.
2. **Given** one logical delivery with several attempts and a successful replay, **when** Overview is loaded, **then** the delivery counts once in its creation cohort. Its current effective outcome and eligible attempt measurements contribute according to the displayed definitions.
3. **Given** no matching data or a failed monitoring request, **when** Overview renders, **then** it distinguishes unavailable, empty, and error results. A dashboard publish action, if shown, uses the existing real event flow.

### User Story 7 - Recover safely from queue and worker interruptions (Priority: P1)

An operator trusts committed work to survive infrastructure interruptions without overlapping sends.

**Why this priority** — Retrying a queue operation must not lose a delivery or authorize a second writer during an active outbound request.

**Independent Test** — Interrupt dispatch before and after enqueue, race workers at claim and send boundaries, and hold a worker after authorization while recovery deadlines pass.

**Acceptance Scenarios**

1. **Given** a durable retry schedule or accepted replay, **when** the queue is interrupted, a submitted job goes missing, or workers restart, **then** the existing recovery process rediscovers the committed work and sends it when due and eligible.
2. **Given** duplicate jobs or simultaneous retry and replay requests for one delivery, **when** they compete, **then** at most one attempt owns the send. Stale workers and completions cannot alter a newer authoritative result.
3. **Given** a stale automatic attempt, **when** it can be safely retired within the recovery window and the policy allows another attempt, **then** one bounded recovery retry is scheduled. If ownership cannot be resolved by the deadline, the delivery becomes Failed with an unknown outcome and no replacement send is authorized.
4. **Given** a scheduled retry whose endpoint is disabled, archived, missing, or has had its URL edited since publication, **when** it reaches the send boundary, **then** it fails with an actionable reason and retains the historical target. This also applies when the URL was edited and then restored.

### Edge Cases

- Retry-After can be absent, malformed, repeated, negative, past-dated, or larger than the cap. Valid delay zero is allowed. The delay, once chosen, is reused after restart.
- A claimed attempt may fail safety or signing checks before a request is issued. It has a processing start and completion but no fabricated request timestamp or response status.
- A receiver can accept an event before the sender sees a timeout or loses the recorded result. Even serial sends can produce duplicate external effects.
- A replay can become ineligible between confirmation and execution or fail admission as a batch is submitted. A denied request cannot occupy a replay slot or create outbound work.
- Endpoint URL paths and query strings can contain secrets. Diagnostics and confirmation show redacted origins. A destination-change indication does not depend on the visible origins being different.
- Historical failed deliveries stay failed on rollout. Historical attempt numbers, timestamps, and available evidence remain visible and no replay audit or future schedule is fabricated.
- Reports handle empty denominators, attempts without measured responses, events that matched no endpoint, calendar boundaries, and formerly failed deliveries with replay in progress.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001** — A recorded 2xx MUST complete the delivery. HTTP 408, 429, and 500–599, transient DNS resolution failures, transient connection errors, and transport timeouts MUST be retryable by default. Other 4xx, redirects, invalid responses, confirmed permanent name failures, TLS verification failures, unsafe destinations, and unavailable signing secrets MUST be terminal by default. If an error cannot be established as transient, it MUST be terminal with a safe reason. Worker interruption follows FR-012.
- **FR-002** — HookRelay MUST offer an enabled application default of 5 total automatic-cycle attempts, 30 seconds initial delay, and 30 minutes maximum delay. An endpoint can inherit the entire application policy or override its four settings. Attempts MUST be whole numbers from 1 to 10. Delay inputs MUST be whole seconds, with 1 second ≤ initial ≤ maximum ≤ 86,400 seconds. Disabled automatic retries mean the initial attempt alone is authorized. An enabled policy with a cap of one has the same attempt limit. Invalid updates MUST leave the saved policy intact.
- **FR-003** — Application settings MUST allow authorized operators to edit defaults, and endpoint settings MUST identify the effective values and their source. Committed policy settings and the policy selected when a new logical delivery is created MUST be durable. Edits affect future deliveries only and MUST NOT move a booked retry or replenish existing budgets. Endpoint activation, target safety, and signing checks still apply at execution.
- **FR-004** — For automatic retry number n, starting at one after the initial attempt, the exponential ceiling MUST be the lesser of maximum delay and initial delay × 2^(n−1). The jittered delay MUST be a uniform whole-second draw from half that ceiling rounded up through the ceiling itself, inclusive. For 429 or 503, a single valid nonnegative delta in whole seconds or a valid HTTP date at or after receipt MUST raise that delay to at least the indicated wait, subject to the configured maximum. Round up a positive fractional wait derived from a date. Malformed, ambiguous, or past-date values fall back to jitter. The chosen due time is measured from response or failure observation and MUST be committed once for each qualifying outcome. Processing can start later when workers are busy.
- **FR-005** — The effective delivery lifecycle MUST distinguish Pending (initial work or confirmed replay queued), Processing (an owned attempt), Scheduled (automatic retry committed for later processing), Delivered (recorded 2xx), and Failed (terminal reason). Normal transitions are Pending → Processing → Delivered, Failed, or Scheduled, and Scheduled → Processing at or after the due time. Pre-send cancellation can go from Pending or Scheduled directly to Failed with a reason. A terminal failure returns to Pending only through an eligible, confirmed manual replay after prior send ownership is resolved. A Delivered record never reopens. Failed reasons distinguish permanent failure, attempts exhausted, retries disabled, configuration blocked, and outcome unknown. A queued item or schedule is not itself a recorded attempt.
- **FR-006** — Manual replay MUST target only a terminally Failed delivery, excluding one with unresolved prior send ownership or any active or scheduled work. The confirmation MUST identify the event ID and type, application, endpoint name, and safe original and target origins, and require explicit acknowledgment if the current configured URL differs. A replay MUST use the confirmed current destination of the same endpoint, original immutable event data, and the same logical delivery ID. It MUST ignore later subscription changes and never create another event or fan out to other endpoints.
- **FR-007** — One accepted replay MUST authorize at most one attempt, outside the automatic policy and without an automatic follow-on. Accepting it MUST durably record who or what authenticated principal requested it, the acceptance timestamp, target, receipt, and delivery. At present the workspace credential identifies the workspace acting as operator. The audit MUST use that stable workspace identity without claiming to identify an individual or retaining credential material. An interrupted replay MUST expose its known or unknown outcome under the same safety rules as other attempts.
- **FR-008** — Replay confirmation MUST withstand resubmission, lost acknowledgments, and concurrent operators. A duplicate of the same confirmation returns the original receipt and does not use another slot. Reusing that confirmation for different targets is rejected. Even distinct confirmations racing for one delivery can admit only one replay of that failure. A subsequent terminal failure requires a new confirmation tied to the new effective outcome. Receipts MUST remain available with the associated delivery history.
- **FR-009** — Bulk replay MUST be explicitly confirmed against a fixed selection of at most 50 distinct delivery IDs. Confirmation MUST show the selection count, identify targets, and require acknowledgment of changed destinations. Unmatched filters or newly matching rows MUST NOT expand selection. A malformed, oversized, or unauthorized batch MUST queue zero items. For an authorized batch, each item is rechecked, and accepted or refused items receive an individual result. Accepted items and receipts survive partial failures. Across individual and bulk requests, admit at most 5 replays per delivery and 100 per workspace in any rolling hour. Apply limits atomically, count only newly accepted items, and report which limit blocked an item. Persist the authorized batch confirmation and its fixed selection before item processing. Make each recorded acceptance, its dispatch intent, and its consumed replay allowance durable together. On resubmission of the same batch confirmation, reauthorize access, return previously recorded item results unchanged, and evaluate only unfinished items against current eligibility, the originally confirmed failure and destination, and current limits. Concurrent resubmissions MUST NOT process an item twice or spend allowance twice. Once all items have a recorded result, further submissions return those results without queuing new work.
- **FR-010** — Before authorizing an automatic retry or replay, HookRelay MUST check that the application and same endpoint are active and the target still matches the approved URL for that work. Automatic retries use the original captured URL and its destination revision. Any committed edit to that URL invalidates the automatic retry, even if a later edit restores the same URL. Replays use the explicitly confirmed current URL and revision. Committed changes before final send eligibility is established MUST be respected. After that boundary an already-authorized request may still finish. A blocked or canceled item MUST report its outcome without rewriting historical destinations. Missing or deleted endpoints cannot send, and ordinary lifecycle changes must retain existing references and history. Reactivating the endpoint does not automatically reopen a terminal failure. Initial delivery matching and destination snapshot behavior remain as in Phase 5.
- **FR-011** — A failure outcome and its retry entitlement and due time, or a replay receipt and its dispatch intent, MUST become durable together. Extend the existing database-backed dispatch and background worker path. The work remains discoverable after a crash before enqueue, lost queue jobs, ambiguous enqueue results, transient Redis or queue failure, or restart. A rollback leaves no runnable work. Duplicate notifications MUST NOT create extra schedules or attempts. Scanning for due work and interrupted attempts MUST be bounded, and stale-state expiry MUST continue even if queue submission is blocked.
- **FR-012** — For a logical delivery, HookRelay MUST serialize claims, preserve one current send owner, and fence any stale attempt from writing a newer result. Time passing or losing a worker connection alone MUST NOT authorize a replacement send. Preserve the Phase 5 recovery rule of at most one safe interruption recovery per automatic cycle, within the remaining automatic attempt budget. For ordinary initial and automatic retry attempts, recovery is eligible at 30 seconds and before a hard expiry at 90 seconds from processing start. Recover only after proving the old attempt was fenced before send authorization or its transport has closed, and only within the policy budget. Interruption-recovery attempts and manual replays have a hard expiry at 30 seconds and never authorize automatic replacement after interruption. At hard expiry, finalize an unresolved send as Failed with an unknown outcome. A recovery attempt that is itself interrupted retains an unknown outcome even when send ownership is resolved. For other expired attempts, report no send only when fencing proves the attempt never obtained send authorization. A closed transport without a recorded result leaves the outcome unknown. After the deadline, HookRelay MUST continue blocking replay until it verifies that the previous attempt has been fenced from sending or that its outbound transport has closed and cannot resume. Store this verification against the earlier attempt without rewriting its finalized outcome. Once verified, the next send requires a fresh manual replay confirmation and all normal eligibility checks. The verification itself queues no work. A late response or outcome, without proof the previous attempt can no longer send, leaves replay blocked and cannot change the authoritative failure.
- **FR-013** — Every processing run MUST have a unique, increasing attempt number for the logical delivery. Its origin MUST be Initial, Automatic retry, or Manual replay. An interruption recovery is labeled as such within Automatic retry. All claimed attempts in the automatic cycle, including pre-send failures and interruptions, consume one budget slot each. Preserve finalized records and show attempt processing start, actual request timestamp if available, completion time, HTTP status if valid, elapsed duration when measured, attempt status, safe category and actionable detail if applicable, and the booked retry due time resulting from that attempt. The current next due time is shown separately and clears when consumed or canceled. Pre-send policy cancellation without a processing run must show a delivery or replay reason without inventing an attempt.
- **FR-014** — Events, Deliveries, and Failed Deliveries MUST show the same effective status and actionable reasons using the existing design system and delivery detail views. Open views with active work MUST refresh without reload, including scheduled and replayed work, and differentiate queued replay from delivery success. Preserve existing versioned client contracts and retired raw-history restrictions. Legacy status fields retain Pending until initial work begins, Processing during the automatic cycle including its scheduled waits, and an immutable terminal result once that cycle ends. Manual replay and its outcomes are visible through modern dashboard reads and never reopen the legacy status. Legacy filtering and history must agree with that projection. Supply modern lifecycle detail through the new delivery API and additive fields in authorized event reads.
- **FR-015** — Failed Deliveries MUST read persisted, paginated records. By default it shows currently terminal failures and replays in progress for previously failed deliveries. Its status filter MUST distinguish those two groups and exclude delivered and unrelated in-progress work. Search exact delivery or event ID and combine with application, endpoint, event type, status, and UTC date filters. Date filtering uses the most recent terminal failure time, retained while replay is in progress. Sort by that time descending with a stable tie-break. Show reason, attempt count, event and endpoint links, replay eligibility, and clear per-action feedback. Successful replay leaves the failure list and remains available in its delivery detail.
- **FR-016** — Overview MUST use authorized persisted events and deliveries for all surfaced delivery indicators, charts, endpoint summaries, and recent event data. It MUST provide a UTC calendar date range, defaulting to the last 14 calendar days including today, with a maximum of 90 days, plus application and endpoint filters. Start is inclusive and the day after the selected end is exclusive. Apply the cohort and measurement rules below, preserve existing visual components, and use the established real publishing workflow when publishing is surfaced.
- **FR-017** — Monitoring and failed-delivery data access MUST scope work to the authorized workspace and matching application before aggregation or pagination. Use bounded date ranges and paginated or capped results, bounded summaries, and query/index support suitable for filtered data reads. The failure list defaults to the last 14 UTC calendar days and allows up to 90 days per query, with navigation to older ranges. Dashboards MUST NOT fetch full attempt histories to compute counts. Broader ranges or inconsistent application/endpoint filters are rejected with clear feedback. Identifiers outside the authorized workspace MUST be denied.
- **FR-018** — Replay, policy updates, timelines, failure data, and metrics MUST authorize access through the existing workspace boundary. An application publishing key does not grant these privileges. Every selected endpoint, application, event, and delivery MUST be validated against ownership, including every item of a bulk request. Authorization failures disclose no foreign record details and cause no writes or enqueue.
- **FR-019** — Every outbound attempt MUST use the Phase 5 shared safety and signing boundary. Enforce public HTTPS outside the exact opt-in local development allowance, validate DNS results and the actual connection target per attempt, block private and other unsafe addresses, preserve TLS verification, prevent DNS rebinding, disallow unchecked proxies and redirects, and preserve the existing inbound size limit and connection and total request deadlines. Sign the exact current request body using the existing timestamped signature contract and the secret current at signing time. A rotation committed before signing takes effect for that attempt. Unavailable secrets block the send. Preserve stable event and delivery IDs and monotonic attempt numbers in receiver metadata. Explain at-least-once delivery and deduplication by logical delivery ID in replay UI and integration guidance.
- **FR-020** — Delivery diagnostics and logs MUST omit credentials, signing secrets, signature values, sensitive headers and URL components, publisher data, raw receiver content, and untrusted raw error strings. Expose safe origins, supported measurements, and bounded controlled reasons. Use structured operational records with workspace/application as applicable, endpoint, event, delivery, attempt, origin, and outcome where known. Surface dispatch recovery and failed jobs for operators. Show original event content only through the authorized event view.
- **FR-021** — Rollout MUST preserve event fan-out, publish idempotency, existing delivery and attempt IDs, historical outcomes and chronology, ownership, signing, and current clients. Historical attempt number one can be labeled Initial, and a second attempt from the Phase 5 recovery path can be labeled Automatic retry with interruption recovery. Use unavailable for evidence the legacy record never captured. Retain Phase 5 ownership and recovery rules for pre-cutover pending or processing work through its original terminal outcome. No existing failed delivery starts retrying on rollout. A replay may be accepted later only under Phase 6 replay eligibility, using affirmative evidence of safe ownership for historical interrupted sends.
- **FR-022** — Release MUST include automated tests and reproducible controlled local validation as described below, pass the constitution's existing quality and security gates, and document the change in delivery and retry semantics as required by the constitution.

#### Monitoring definitions

All delivery counts and UTC daily buckets use one row per logical delivery, grouped by original delivery creation time. Results describe the selected cohort's current state and may change when a replay resolves. The UI MUST label cohort trends accordingly.

| Measure | Definition |
| --- | --- |
| Total deliveries | All logical deliveries in the filtered creation cohort. An event creates zero or more deliveries under existing matching rules. |
| Successful and failed deliveries | Current Delivered and terminal Failed counts in the cohort, including unknown outcomes in Failed. Pending, Processing, and Scheduled contribute to neither. |
| Pending retries | Cohort deliveries currently Scheduled for an automatic retry, including overdue work waiting to start. Excludes queued manual replay and work already processing. |
| Delivery success rate | Successful ÷ (successful + failed), as a percentage. Display unavailable when no delivery is terminal. |
| Average delivery response time | Arithmetic mean of measured durations for completed attempts with a valid HTTP response belonging to cohort deliveries, including retries and replays and excluding attempts without a measured response. Label the measure as attempt-based and show the sample count or unavailable when empty. |
| Delivery volume and failure trend | UTC daily counts of all logical deliveries and currently terminal failures grouped by original creation date. Show zero-count days within the selected range. |
| Endpoint performance | The same counts, success rate, and response-time definition grouped by endpoint in the selected scope, including historical activity for archived endpoints. |
| Recent events, if displayed | Persisted events filtered by event acceptance date and application. When an endpoint is selected, include only events with a delivery to that endpoint. Show each event once. |

#### Automated release verification

- Verify HTTP and transport classification, deterministic jitter bounds and cap, both Retry-After formats and invalid values, attempt accounting, success after retry, exhaustion, and disabled policies. Include inheritance, overrides, invalid input, and unchanged schedules after edits.
- Exercise authorization, cross-workspace filtering and aggregation, single and bulk replay, audit attribution, duplicate requests and competing confirmations, batch limits, and per-item results. Interrupt a partially processed batch, then resubmit it concurrently and verify that recorded acceptances and refusals are returned unchanged, remaining items are rechecked, and no accepted item is queued or charged twice. Verify timeline persistence and legacy interpretation.
- Exercise concurrent claims, paused workers at the send boundary, stale owners, interrupted jobs, lost acknowledgments, queue outages and restarts, Redis-independent expiry, safe late results, and retry rediscovery. For a terminal unknown outcome, verify that replay is denied before send closure is proved, remains denied on an unverified late result, and can be confirmed after closure is verified without rewriting the original attempt. Verify endpoint changes and lifecycle, including URL edit and reversion, expiry at the boundary for each attempt kind, signing-secret rotation, and shared destination safety on retry and replay with negative tests. Exercise schedules committed during a queue outage independently of retries already scheduled before an outage.
- Cover request and relevant model/service behavior, frontend logic and states, and browser flows for publish, inspect, retry, replay, and monitoring. Use deterministic clocks and stub outbound webhook traffic in automated tests. Run Phase 3–5 regression suites, including applications and API keys, endpoint and subscription lifecycle, publish idempotency and limits, signed delivery, and redacted history.

#### Controlled local end-to-end acceptance

1. Start the existing development stack and its opt-in local receiver. Use the exact development receiver host and port allowed by the current [receiver setup](../../dev-webhook-receiver/README.md). Use a disposable development application, a subscribed endpoint, and synthetic events. Configure the receiver with the endpoint's disposable signing secret using the existing setup and keep the secret out of evidence.
2. Phase 6 validation MUST document the receiver controls for repeatable responses, response sequences, Retry-After, a response delay beyond the outbound deadline, and resetting state between scenarios. For each row below, reset the receiver, select its behavior, publish one new event through the dashboard, then follow the named delivery in Events and Deliveries. Use a three-attempt policy with a two-second initial delay and a ten-second maximum delay. For the availability case, use a longer initial delay if needed to give yourself time to restore the receiver. Finish each run before resetting shared receiver state.
3. Compare receiver observations with the open frontend timeline and the final status. Record delivery ID, attempt origins and numbers, observed status or timeout, scheduled times where applicable, and signature verification. Do not include secrets or raw payloads in evidence.

| Receiver behavior | Expected frontend outcome |
| --- | --- |
| Always HTTP 200 | One Initial attempt reports 200. Delivery ends Delivered with no retry. |
| Always HTTP 500 | Attempts 1–3 report 500, with two Scheduled transitions. Delivery ends Failed, attempts exhausted. |
| HTTP 503 twice, then HTTP 200 | Attempts report 503, 503, 200 in order. Delivery ends Delivered. |
| HTTP 429 with Retry-After of 8 seconds, then HTTP 200 | History shows 429 and a next due time eight seconds after response observation. The retry cannot send early and the delivery then ends Delivered. |
| Delay the response for 12 seconds on every request | Attempts report timeouts without invented response codes. Delivery ends Failed after three attempts. |
| Permanent HTTP 400 | One Initial attempt reports 400. Delivery ends Failed without a retry. |
| Temporarily unavailable, then available | Observe a controlled transient failure and a Scheduled transition. Restore the receiver before the remaining budget is used, then verify a successful retry with the same delivery ID. |

4. After the always-500 run, switch the receiver to 200 and replay the failed delivery from Failed Deliveries. Confirm the selected event and endpoint. Verify queued and successful feedback, the Manual replay entry as attempt 4, the same delivery ID, removal from the failure list, and one logical delivery in Overview. Use the local receiver for these checks. An external inspection endpoint is optional and cannot substitute for the controlled failure tests.

#### Out of scope

New event ingestion or authentication infrastructure, billing and subscriptions, email or SMS notifications, advanced alerting, external monitoring integrations, enterprise analytics, extra message brokers, microservices, new endpoint deletion workflows, and unrelated dashboard redesigns.

### Key Entities

- **Application retry policy and endpoint override** — Application defaults and optional endpoint replacement values, with an effective policy captured per new logical delivery.
- **Logical delivery** — Existing event-to-endpoint identity with an original destination, effective state, attempt budget, current work owner, and optional durable next due time.
- **Delivery attempt** — One processing run with its send origin, sequence, historical destination, lifecycle timestamps, outcome, and safe diagnostic fields.
- **Replay request and batch receipt** — An authorized intent tied to a specific failure, confirmed target, and initiator, with acceptance and per-item outcomes.
- **Monitoring cohort** — A workspace-scoped set of persisted logical deliveries and related measurements for the selected date range, application, and endpoint.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001** — The seven controlled receiver scenarios reproduce their expected timelines and final outcomes. The 503/503/200 case uses three attempts, HTTP 400 uses one, and the always-500 case uses exactly its configured cap. Every observed automatic retry starts at or after its booked due time.
- **SC-002** — Policy and timing checks match the configured limits for every tested delivery, including both supported Retry-After forms. Editing the policy leaves 100% of existing booked due times unchanged.
- **SC-003** — Ten concurrent submissions of the same eligible replay yield one accepted receipt and at most one manual send. A 51-item bulk request queues zero work. Mixed eligible and ineligible items in an authorized in-limit batch each return an accurate result. For a batch interrupted after partial processing, resubmission accounts for all originally selected items with zero duplicate admissions and zero admissions outside the selection.
- **SC-004** — Every prior attempt remains inspectable after retry and replay. On a healthy development stack, open foreground delivery views reflect new attempt and effective-status updates within five seconds without a reload.
- **SC-005** — For the fixed monitoring fixture, every aggregate and daily bucket matches the defined counts and arithmetic. A replayed delivery contributes one logical delivery, and no failure or monitoring test exposes foreign workspace data. For a representative workspace fixture with 10,000 deliveries and 30,000 attempts over 90 days, the first filtered failure page and monitoring summary each render within two seconds in at least 19 of 20 runs on a healthy development stack. Repeat the measurement with the same row counts concentrated into deep replay histories for a subset of deliveries. The longer histories preserve the same aggregate definitions and latency target.
- **SC-006** — With ten due items committed while queue submission is unavailable, all ten are found and begin processing within two minutes after healthy service resumes. Controlled concurrency and stale-worker scenarios produce zero overlapping sends and zero replacement sends for unresolved ownership. Late verification leaves the original outcome unchanged and queues zero sends. A new eligible confirmation can queue one manual attempt.
- **SC-007** — Destination-safety tests observe zero prohibited connections or followed redirects. Test credentials and secrets never appear in delivery history or operational diagnostics. All authorized rotation cases verify with the expected secret and all unauthorized replay, configuration, and monitoring cases are denied.
- **SC-008** — All Phase 6 automated acceptance tests and Phase 3–5 regression suites pass with outbound requests stubbed. The full local checklist can be run from a fresh development setup using the documented receiver controls.

## Assumptions

- The [Phase 5 specification](../004-verify-webhook-delivery/spec.md) and [repository status and cutover notes](../../README.md#phase-5-delivery-cutover) describe the baseline. Source inspection confirmed durable delivery rows and a worker sweep, one bounded crash-recovery path, persisted attempts, immutable event data, real Events and Deliveries, and a redacted v2 delivery-history reader. Failed Deliveries and Overview still use the frontend simulation. Phase 6 extends the existing screens.
- PostgreSQL remains the durable source of truth for policies, dispatch, and history. The existing Sidekiq and Redis infrastructure, dispatcher, sweeper, and shared outbound client are the baseline. The repository's actual outbound client uses Net::HTTP. Phase 6 does not require a transport replacement. Preserve Recharts and the existing dashboard design system.
- The workspace token is the current dashboard authorization model. Replay attribution is at workspace level because the current model does not identify individuals. An endpoint belongs to one application and policy inheritance has one level.
- The selected defaults, ranges, replay limits, and monitoring windows are Phase 6 product assumptions. Retry classification is uniform across endpoints. Manual replay stays a single explicit attempt independent of automatic retry policy.
- The current local development receiver provides fixed response status and signature capture. Response sequences, Retry-After, timeout simulation, and deterministic resets are Phase 6 acceptance deliverables for the existing receiver. The local environment is the only one that can opt into that receiver's private address.
