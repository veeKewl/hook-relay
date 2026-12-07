# Feature Specification: Event Ingestion & Asynchronous Webhook Delivery

**Feature Branch**: `003-event-ingestion-delivery`

**Created**: 2026-12-07

**Status**: Draft

**Input**: User description: "HookRelay Phase 5: allow external applications to publish events through HookRelay's authenticated REST API. HookRelay must persist accepted events, identify subscribed webhook endpoints, create delivery records, and asynchronously send signed HTTP POST requests using Sidekiq. Establishes the actual webhook delivery engine, building on completed Phase 3 (Application Management & API Authentication) and Phase 4 (Webhook Endpoints & Event Subscriptions). Covers: versioned event-publishing endpoint with idempotency; subscription matching and delivery-record creation; durable, asynchronous dispatch (addressing the database-to-queue reliability problem); outbound HTTP delivery with HMAC-SHA256 signing; delivery attempt/outcome persistence; frontend integration for Events and Deliveries; a safe local integration test receiver; SSRF protection enforced at delivery time; at-least-once reliability semantics. Explicitly excludes configurable retry policies, exponential backoff, dead-letter queues, manual/bulk replay, advanced analytics, and additional infrastructure."

## Clarifications

### Session 2026-12-07

- Q: The source assumes an existing "application API key mechanism" and says the source application must be *derived from the authenticated credential alone* (its example publish request carries no application identifier). The actual Phase 3/4 implementation has only one credential — a single `X-Workspace-Token` per workspace, which can own several applications. Should Phase 5 introduce a new, per-application credential, or reuse the workspace token with a validated application ID? → A: Introduce a new, additive, application-scoped API key as the sole credential for the event-publishing endpoint. An application may hold several, independently labeled and revocable keys (matching the existing mock API Keys page's `ApiKey` shape). The existing `X-Workspace-Token` is untouched and continues to authenticate every other endpoint, including the dashboard's own test-publish action. Issuing, displaying once, listing, and revoking these keys — and wiring the existing mock API Keys page to them — is in scope for this phase (see User Story 9).
- Q: Phase 4 stores a webhook endpoint's signing secret only as a one-way salted hash, which cannot be reversed to compute an HMAC signature at send time. How should Phase 5 give the delivery pipeline a usable secret? → A: Add a new, separately encrypted-at-rest signing-secret column, used only by the delivery pipeline, alongside the existing hash/prefix display fields. Every endpoint created under Phase 4 has no usable secret yet and is treated as needing rotation (and visibly flagged as such in the Endpoints UI) until its owner rotates it to populate the new column. This is a narrow, explicitly documented amendment to Phase 4's FR-008 ("never reversibly encrypted" becomes "never stored as plaintext; encrypted-at-rest, decryptable only by the delivery pipeline"), not a reopening of the rest of Phase 4.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Publish an event through the API (Priority: P1)

An application developer sends an HTTP request to HookRelay's event-publishing
endpoint, authenticated with a credential that identifies that one
application, to tell HookRelay that something happened — so every webhook
endpoint currently subscribed to that kind of event can eventually be
notified.

**Why this priority**: Nothing else in this feature has anything to act on
until an event can be accepted and durably stored; this is the entry point
every other story depends on.

**Independent Test**: Can be fully tested by sending a valid publish request
with a valid credential and confirming a unique event is created, persisted,
and returned with an acceptance response — independent of subscription
matching, dispatch, or delivery.

**Acceptance Scenarios**:

1. **Given** a valid, active credential identifying one application and a
   request body with a supported event type and a JSON object payload,
   **When** the developer publishes it, **Then** HookRelay accepts the
   request immediately, assigns the event a unique identifier and creation
   timestamp, persists it associated with that one application, and
   responds without waiting for any webhook endpoint to be contacted.
2. **Given** a missing, malformed, revoked, or unrecognized credential,
   **When** a publish request is sent, **Then** HookRelay rejects it before
   reading or persisting any event data, with a response that reveals
   nothing about whether any particular application or credential exists.
3. **Given** an event type that is not in the global event-type catalog, or
   is not in the authenticated application's supported event types, **When**
   it is published, **Then** HookRelay rejects the request with a specific,
   actionable error naming the problem, and persists no event.
4. **Given** a payload that is missing, is not a JSON object, or exceeds the
   documented size limit, **When** it is published, **Then** HookRelay
   rejects the request with a specific error and persists no event.
5. **Given** a publish request that includes an idempotency key not
   previously used by that application, **When** it is submitted, **Then**
   the event is created normally and that idempotency key becomes associated
   with it.
6. **Given** a publish request repeated with the same idempotency key and
   the same application, event type, and payload as an earlier accepted
   request, **When** it is submitted again (e.g. after a client-side retry
   or timeout), **Then** HookRelay returns the original event rather than
   creating a second one, with no duplicate event, delivery record, or
   outbound delivery resulting from the repeat.
7. **Given** a publish request reusing an idempotency key already used by
   that same application, but with a different event type or payload,
   **When** it is submitted again, **Then** HookRelay rejects it with a
   specific conflict error and creates no new event.
8. **Given** two different applications, **When** each publishes using the
   same idempotency key value, **Then** both are treated as independent and
   both succeed, because idempotency keys are scoped per application.
9. **Given** an application that has been archived, **When** a publish
   request identifying that application is sent, **Then** HookRelay rejects
   it with a specific error and persists no event.

---

### User Story 2 - Identify subscribed endpoints and create delivery records (Priority: P1)

Immediately after an event is accepted, HookRelay determines which of the
event's own application's webhook endpoints are currently eligible to
receive it, and creates exactly one delivery record per eligible endpoint,
capturing the destination to use.

**Why this priority**: An accepted event that nobody is ever notified about
delivers no value; this is the step that turns "data was stored" into
"something will actually be sent," and it must happen deterministically and
exactly once per eligible endpoint before any dispatch work can be trusted.

**Independent Test**: Can be fully tested by seeding endpoints in various
states (active/disabled/archived, with matching/non-matching subscriptions)
against a single application, publishing one event, and confirming the
resulting set of delivery records exactly matches the eligible endpoints —
independent of actual HTTP dispatch.

**Acceptance Scenarios**:

1. **Given** an application with three active, enabled endpoints subscribed
   to the published event's type and two endpoints that are not (one
   disabled, one subscribed to a different event type), **When** the event
   is published, **Then** exactly three delivery records are created, one
   per eligible endpoint, and none for the other two.
2. **Given** an endpoint belonging to a different application than the one
   that published the event, **When** that event is matched against
   subscriptions, **Then** that endpoint is never considered, even if it
   happens to be subscribed to the same event type name.
3. **Given** a published event with zero currently-eligible subscribed
   endpoints, **When** publication completes, **Then** the event is still
   accepted and persisted exactly as in User Story 1, no delivery records
   are created, and this is never reported as an error or a partial failure.
4. **Given** the same accepted event, **When** delivery-record creation is
   attempted more than once for it (for example due to a retried background
   step or two workers racing on the same event), **Then** at most one
   delivery record is ever created per (event, endpoint) pair — no duplicate
   delivery records result.
5. **Given** an endpoint matched for delivery, **When** its delivery record
   is created, **Then** the record captures which destination URL was
   selected for that delivery at that moment.

---

### User Story 3 - Queue asynchronous webhook delivery durably (Priority: P1)

HookRelay dispatches each delivery record's outbound work in the background,
so that publishing an event never waits on a slow or unreachable external
destination, and so that an accepted event's deliveries are never silently
lost even if the queue cannot be reached at the moment of publication.

**Why this priority**: Durable, asynchronous dispatch is the structural
property that makes the rest of the feature trustworthy; without it, a
transient queue outage could silently drop deliveries for events that were
already accepted, which breaks the product's core reliability promise.

**Independent Test**: Can be fully tested by publishing events under normal
conditions and under a simulated background-queue submission failure, and
confirming that in both cases every persisted delivery record is eventually
handed to a worker for processing, with the once-per-record guarantee
described below — independent of what the worker does with it (covered by
User Story 4).

**Acceptance Scenarios**:

1. **Given** a newly created delivery record, **When** the system finishes
   creating it, **Then** the record and its association to its event and
   endpoint are durably persisted before any attempt is made to hand it to
   the background queue.
2. **Given** a delivery record has been persisted, **When** the attempt to
   enqueue its background job fails (e.g. the queue backend is briefly
   unreachable), **Then** the delivery record is not lost — it remains
   discoverable and is still eventually dispatched, without requiring the
   original publish request to be resubmitted.
3. **Given** many delivery records created in a short window, **When**
   multiple background workers run concurrently, **Then** no delivery record
   is processed by two workers at once in a way that results in two
   outbound HTTP requests being sent for the same delivery under normal
   (non-crash) operation.
4. **Given** a delivery record that has already reached a terminal outcome
   (delivered or failed), **When** processing for it is triggered again for
   any reason (a duplicate enqueue, a job retry, a worker race), **Then** no
   additional outbound HTTP request is sent for it — reprocessing a terminal
   delivery record is a safe no-op.
5. **Given** a delivery record left in "processing" because the worker
   handling it crashed or was forcibly restarted before recording an
   outcome, **When** the system detects that it has sat in "processing" past
   a documented staleness threshold, **Then** it is recovered and given one
   further attempt (see User Story 4, Scenario 9) rather than being left
   stuck indefinitely — up to a hard cap of 2 attempts in a delivery
   record's total lifetime (its original attempt plus this one recovery
   attempt), never unbounded automatic retrying.
6. **Given** a delivery record whose recovery attempt (Scenario 5) *also*
   goes stale in "processing" without a recorded outcome, **When** the
   system next detects it past the staleness threshold, **Then** it is not
   given a third attempt — it is instead marked "failed" with a specific
   "outcome unknown (interrupted)" error category and left in that terminal
   status permanently, so no delivery record can ever remain in
   "processing" forever.
7. **Given** a delivery record still legitimately in "processing" (its
   staleness threshold has not yet passed), **When** the background job
   system's own automatic re-execution invokes its processing a second time
   for any reason, **Then** that re-execution takes no action and sends no
   additional outbound HTTP request — only a delivery record that has
   actually crossed the staleness threshold may ever be given a further
   attempt.

---

### User Story 4 - Perform the outbound HTTP delivery (Priority: P1)

For each delivery record a background worker picks up, HookRelay sends one
signed HTTP POST request to the endpoint's destination, and records exactly
what happened — whether it succeeded, was rejected by the destination, or
could not be completed at all.

**Why this priority**: This is the step that actually fulfills the product's
promise to the receiving application; everything before it exists to get a
well-formed delivery to this point, and everything after it (User Story 6)
exists to report what this step produced.

**Independent Test**: Can be fully tested, with outbound HTTP calls mocked,
by processing delivery records against destinations that return a success
response, an error response, and a network failure/timeout, and confirming
each outcome is recorded accurately — independent of how the record was
created.

**Acceptance Scenarios**:

1. **Given** an eligible, unprocessed delivery record, **When** a worker
   processes it, **Then** HookRelay sends one HTTP POST request, with a
   JSON body containing the event's type and payload, to the destination
   URL captured on the delivery record.
2. **Given** that outbound request, **When** it is sent, **Then** it carries
   headers identifying the event, the delivery, the event type, and the time
   the request was sent, in addition to the signature headers from User
   Story 5.
3. **Given** a destination that responds with any 2xx status, **When** the
   response is received, **Then** the delivery is recorded as delivered,
   together with the response status, the time taken, and the attempt and
   completion timestamps.
4. **Given** a destination that responds with a 4xx or 5xx status, **When**
   the response is received, **Then** the delivery is recorded as failed,
   together with the response status actually received, the time taken, and
   a specific error category.
5. **Given** a destination that cannot be reached, refuses the connection,
   or does not respond within the documented timeout, **When** that occurs,
   **Then** the delivery is recorded as failed with a specific error category
   describing the kind of network failure, and no response status is
   fabricated.
6. **Given** any outbound delivery attempt, **When** it is sent, **Then**
   HookRelay never automatically follows an HTTP redirect returned by the
   destination — a redirect response is itself treated as the attempt's
   outcome, not followed.
7. **Given** publication of an event with subscribed endpoints, **When** the
   publish request is served, **Then** the request completes and responds
   without waiting for any of the resulting deliveries' outbound HTTP calls
   to finish, succeed, or fail.
8. **Given** a delivery that reached a terminal outcome (delivered or
   failed) on its one recorded attempt, **When** that outcome is terminal,
   **Then** no further automatic delivery attempt is scheduled for it within
   this feature (configurable retry scheduling is explicitly out of scope).
9. **Given** a delivery record recovered from a stale "processing" state per
   User Story 3, Scenario 5, **When** it is given its one bounded recovery
   attempt, **Then** that attempt follows the exact same rules as any other
   (Scenarios 1–6) and, once it reaches a terminal outcome, is subject to
   Scenario 8 exactly as any other delivery; if instead that recovery
   attempt itself goes stale, User Story 3, Scenario 6 applies and no third
   attempt is ever made.

---

### User Story 5 - Sign outgoing webhook payloads (Priority: P1)

A receiving application can cryptographically verify that a webhook request
it received genuinely originated from HookRelay and has not been tampered
with in transit, using a documented, versioned signature scheme and the
endpoint's own signing secret.

**Why this priority**: An unsigned webhook is not trustworthy to any
receiver; signing is not a separable enhancement, it is part of what makes
User Story 4's delivery meaningful, and every other P1 story in this feature
exists to get a signed request sent.

**Independent Test**: Can be fully tested by generating a signature for a
known payload, secret, and timestamp, and confirming that an independent
verification routine (reference implementation) using the same inputs
accepts it, while a tampered payload, a mismatched secret, or an expired
timestamp is rejected — independent of the network call itself.

**Acceptance Scenarios**:

1. **Given** an endpoint with a usable signing secret, **When** a delivery
   is sent to it, **Then** the request carries a signature header computed
   as an HMAC-SHA256 over the exact raw bytes of the request body combined
   with a signing timestamp, a separate timestamp header carrying that same
   timestamp, and an explicit signature-scheme version identifier.
2. **Given** the signature, timestamp, and raw body from a genuine HookRelay
   delivery, **When** a receiver recomputes the HMAC using its own copy of
   the endpoint's signing secret and compares it to the received signature
   using a constant-time comparison, **Then** verification succeeds.
3. **Given** a payload that has been altered after signing (even by one
   byte), **When** a receiver verifies it, **Then** verification fails.
4. **Given** a signed request whose timestamp is older than the documented
   verification window, **When** a receiver checks it per the documented
   scheme, **Then** the documented guidance tells the receiver to treat it
   as expired/replayable and reject it, even if the signature itself is
   otherwise valid.
5. **Given** an endpoint whose signing secret is rotated, **When** a
   delivery that was already queued before the rotation is actually sent
   afterward, **Then** it is signed with whichever secret is current for
   that endpoint at the moment of sending (not a secret value captured
   earlier), and this behavior is documented so a receiver mid-rotation
   understands why verification could briefly fail if it has not yet
   updated its own stored secret.
6. **Given** any log entry, error message, or API response produced by this
   feature, **When** it is generated under any condition, **Then** it never
   contains a signing secret's value, in plaintext or any encrypted/encoded
   form.
7. **Given** a developer integrating with HookRelay, **When** they consult
   HookRelay's documentation, **Then** they find the exact canonical string
   that is signed, the header names and formats used, the signature-scheme
   version, the verification-window guidance, and a working, runnable
   example that verifies a real signed payload — replacing the existing
   documentation example, which currently shows only a bare body hash with
   no timestamp or version.

---

### User Story 6 - Persist delivery attempts and outcomes (Priority: P1)

An application owner can always answer "what happened the last time
HookRelay tried this delivery?" — including its current status, the HTTP
outcome, timing, and a useful diagnostic reason when it failed — without
needing direct database or log access.

**Why this priority**: Durable, trustworthy outcome records are what make
every earlier story auditable and debuggable; without this, a correctly
built delivery pipeline would still be a black box to the people relying on
it.

**Independent Test**: Can be fully tested by driving delivery records
through each defined status and outcome (mocking the HTTP layer) and
confirming every required field is present, accurate, and durable across a
restart — independent of the frontend surfacing it.

**Acceptance Scenarios**:

1. **Given** a newly created delivery record, **When** it is created,
   **Then** it has a unique identifier, is associated with its event and its
   destination endpoint, and starts in the "pending" status.
2. **Given** a pending delivery record a worker has picked up, **When**
   processing begins, **Then** its status becomes "processing", a new
   attempt record is started with its own attempt number, and an attempt
   timestamp is recorded before the outbound HTTP call is made.
3. **Given** a delivery record in "processing", **When** the outbound call
   resolves (success, HTTP error, or network failure), **Then** its status
   becomes a terminal status ("delivered" or "failed"), and that attempt's
   response status (when one was received), response duration, completion
   timestamp, destination URL actually used, and — for a failure — a
   specific error category, are recorded together, atomically, as a single
   consistent outcome.
4. **Given** an endpoint whose configuration (destination URL, status) has
   changed since a delivery record targeting it was created, **When** that
   delivery record's history is later viewed, **Then** it still shows the
   destination that was actually used for each of its attempts, not the
   endpoint's current configuration.
5. **Given** a delivery's recorded diagnostic information, **When** it is
   stored or displayed, **Then** it never includes the endpoint's signing
   secret, any credential used to authenticate publishing or dashboard
   access, or an unbounded copy of the destination's response body — only a
   bounded, truncated diagnostic excerpt.
6. **Given** two delivery records for the same endpoint that both reach a
   terminal status at nearly the same time, **When** their outcomes are
   persisted, **Then** neither write corrupts or overwrites the other's
   outcome.
7. **Given** a delivery record that received more than one attempt (per
   User Story 3, Scenario 5), **When** its history is viewed, **Then** every
   individual attempt it received is separately visible, each with its own
   outcome, not only the most recent one.

---

### User Story 7 - Integrate event publishing and delivery inspection into the frontend (Priority: P1)

An authorized dashboard user views real, live events and their resulting
deliveries — not the existing simulated demo data — including full payloads,
delivery statuses, and HTTP outcomes, and can publish a real test event
directly from the dashboard to see the whole pipeline work end to end.

**Why this priority**: Everything built in this feature is only as useful as
an application owner's ability to actually see it; this story is what turns
"the backend works" into a product capability someone can use, and it is the
story the other P1 backend stories collectively exist to make demonstrable.

**Independent Test**: Can be fully tested by publishing a real event (via
the dashboard's own test-publish action or the API), and confirming the
Events and Deliveries pages reflect it — list, detail, status, and
payload/response content — with correct loading, success, error, and empty
states, independent of any other frontend page.

**Acceptance Scenarios**:

1. **Given** an authorized dashboard user, **When** they open the Events
   page, **Then** they see real published events for their workspace's
   applications (not the existing simulated demo data), each showing its
   type, owning application, and creation time.
2. **Given** a specific event, **When** the user opens its detail view,
   **Then** they see its full JSON payload and the list of delivery records
   it produced, including an explicit, visible note when it produced none.
3. **Given** the Deliveries page, **When** the user opens it, **Then** they
   see real delivery records with their current status, and can open any one
   of them to see each attempt's HTTP response status, response timing, and
   — for a failed or not-yet-delivered delivery — a specific, readable
   failure reason; while that delivery's detail view stays open, its status
   and outcome update to reflect what actually happens, without the user
   needing to manually refresh the page.
4. **Given** the dashboard, **When** the user chooses to publish a test
   event (selecting one of their applications and an event type it
   supports, and supplying a payload), **Then** a real event is published on
   that application's behalf, authenticated through the dashboard's own
   existing sign-in, and the user is taken to or shown its resulting
   event/delivery records.
5. **Given** any of the Events or Deliveries views, **When** data is loading,
   fails to load, or is empty, **Then** the user sees a distinct, clear
   loading, error, or empty state rather than a blank or broken screen.
6. **Given** the existing Failed Deliveries and Overview pages, which remain
   on simulated demo data in this phase, **When** a user views them,
   **Then** they are visibly and unambiguously labeled as showing demo data,
   so a user cannot mistake them for the now-real Events and Deliveries
   pages.

---

### User Story 8 - Provide a safe local integration test receiver (Priority: P1)

A developer working on HookRelay can register a destination that lives
entirely within the local development environment, see the actual signed
HTTP requests HookRelay sends to it, verify the signature itself, and make
it answer with a chosen status code — so the complete pipeline can be
exercised end to end without touching any real external system.

**Why this priority**: Without this, Stories 4 and 5 can only be verified by
reading code and mocked tests; a real, safe receiver is what lets a
developer (and automated local/CI smoke checks) prove the actual pipeline
works, while every other story's automated tests use mocked HTTP instead of
this receiver.

**Independent Test**: Can be fully tested by registering the receiver as an
endpoint in a local development environment only, publishing an event that
matches its subscription, and confirming the receiver recorded the exact
headers and body HookRelay sent, that its signature verification passed,
and that it can be configured to answer 200, 400, 500, or 503 to exercise
each of User Story 4's outcome paths.

**Acceptance Scenarios**:

1. **Given** a development environment, **When** a developer points an
   endpoint at the local test receiver's specific, allow-listed address,
   **Then** both registering that endpoint and actually delivering to it
   succeed, through a narrow, explicitly-scoped amendment to the existing
   destination-safety check that names that address and nothing else
   (which otherwise rejects it, being a private, non-HTTPS address), without
   weakening that check for any other address.
2. **Given** a production-configured environment, **When** any attempt is
   made to register an endpoint at the local test receiver's address, or to
   actually deliver to it, **Then** it is rejected exactly as any other
   unsafe destination would be — the development allowance has no effect
   outside development.
3. **Given** an event delivered to the receiver, **When** it arrives,
   **Then** the receiver captures the full headers and JSON body it
   received and independently recomputes and checks the signature using the
   documented scheme from User Story 5, reporting whether it matched.
4. **Given** the receiver, **When** a developer configures its next response,
   **Then** it answers the next incoming delivery with the chosen status
   (200, 400, 500, or 503) so each of User Story 4's success/failure paths
   can be produced on demand.

---

### User Story 9 - Issue and manage application API keys (Priority: P1)

An application owner creates one or more API keys for a specific
application, each shown in full exactly once at creation, so that
application's own systems can authenticate event-publishing requests
without ever using the dashboard's own workspace-wide credential; the owner
can later list, identify, and revoke any key.

**Why this priority**: User Story 1's publish endpoint has no way to
authenticate a request without this capability — it is a hard prerequisite,
not an enhancement, and it also finally wires up the existing (currently
mock) API Keys page to real data.

**Independent Test**: Can be fully tested by creating a key for an
application, confirming its plaintext value appears only in the creation
response, publishing an event with it (per User Story 1), then revoking it
and confirming it no longer authenticates any further publish request —
independent of event publishing's other validation rules.

**Acceptance Scenarios**:

1. **Given** an authorized dashboard user and one of their own applications,
   **When** they create a new API key for it with a label, **Then** a key
   is generated, its full plaintext value is returned exactly once in the
   creation response, and it is immediately usable to authenticate publish
   requests for that application.
2. **Given** that same key, **When** the user lists their application's
   keys afterward, **Then** they see its label, a non-sensitive prefix, its
   creation time, and its revoked/active state — never its plaintext value
   again, through any standard read.
3. **Given** an application that already has an active key, **When** the
   owner creates a second key for it, **Then** both keys independently and
   simultaneously authenticate publish requests for that application (to
   support rotating in a new key before revoking an old one).
4. **Given** an active key, **When** the owner revokes it, **Then** it
   immediately and permanently stops authenticating any further publish
   request, while any event it already published remains unaffected, and
   revoking an already-revoked key returns a clear, non-destructive response
   rather than an error.
5. **Given** an application belonging to a different workspace than the
   requester, **When** the user tries to create, list, or revoke a key for
   it, **Then** the system responds as if that application does not exist.

---

### Edge Cases

- What happens when a publish request's credential is valid but its
  identified application has been archived since the credential was issued?
  → Rejected with a specific error; no event is persisted (User Story 1,
  Scenario 9).
- What happens when an application is archived in the brief window between
  an event already being accepted and its subscribed endpoints being
  matched? → Treated as a race: matching re-checks whether the publishing
  application is currently archived and, if so, creates no delivery
  records for that event (equivalent to Scenario 3 of User Story 2), rather
  than relying solely on the check already performed at publish time.
- What happens when a delivery record is created for an endpoint, and that
  endpoint is disabled or archived before a worker gets to process the
  record? → The delivery is still attempted using the destination captured
  at the delivery record's creation time; an endpoint's status only affects
  whether *future* delivery records are created for it, not a delivery
  record that already exists. This keeps the dispatch path simple and
  avoids a second, racy eligibility check between creation and send.
- What happens when a webhook endpoint has no usable signing secret value
  available for sending (e.g. a Phase-4-era endpoint not yet rotated)? →
  Its delivery is recorded as failed with a specific, visible diagnostic
  reason ("endpoint secret needs rotation"), never sent unsigned.
- What happens when the same destination URL is used by endpoints across
  more than one application? → Each endpoint's deliveries are entirely
  independent; there is no cross-endpoint or cross-application deduplication
  of outbound requests.
- What happens when a worker actually completes an outbound HTTP call
  successfully but crashes before recording that outcome? → HookRelay cannot
  distinguish this from a call that never completed; the delivery is
  recovered and given its one bounded further attempt once it is detected as
  stale (User Story 3, Scenario 5), which can result in the destination
  receiving the same logical event twice. This is accepted and documented,
  not solved by this feature: a delivery's unique identifier is sent as a
  header on every attempt specifically so a receiver can deduplicate. If
  that same crash-before-recording pattern recurs on the recovery attempt
  itself, the delivery is marked "failed" ("outcome unknown (interrupted)")
  rather than retried a third time (User Story 3, Scenario 6) — it is never
  left in "processing" forever.
- What happens when an idempotency key is reused with an identical payload
  but a different event type, or an identical event type but a different
  payload? → Rejected as a conflict in both cases (User Story 1, Scenario
  7) — the whole request (event type and payload together) must match the
  original for the key to be treated as a safe replay.
- What happens when a publish request is sent without an idempotency key?
  → It is accepted and processed normally as a new event every time; the
  idempotency key is optional, not required.
- What happens when a published event's type was supported at some earlier
  point but the application's supported set has since been narrowed? →
  Publication is validated against the application's *current* supported
  event types at the moment of publishing, not any earlier state; an
  unsupported type is rejected (User Story 1, Scenario 3).
- What happens to in-flight delivery processing if the application restarts
  or redeploys mid-attempt? → Equivalent to a worker crash: no data is
  corrupted, and the delivery is recovered under the same bounded-attempt
  rule as any other stale "processing" record.
- What happens when all of an application's API keys are revoked? → The
  application can no longer publish events until a new key is created for
  it; nothing about its existing events, endpoints, or subscriptions is
  affected.

## Requirements *(mandatory)*

### Functional Requirements

**Event publishing & idempotency**

- **FR-001**: System MUST provide a versioned endpoint, consistent with the
  existing API's routing and response conventions, that accepts a JSON
  request containing an event type and a JSON object payload and publishes
  it as a new event.
- **FR-002**: System MUST authenticate every publish request with an
  application-scoped API key (see User Story 9) and MUST derive the
  publishing application solely from that key; no client-supplied
  application identifier is accepted or trusted for this endpoint.
- **FR-003**: System MUST reject a publish request with a missing, malformed,
  revoked, or unrecognized credential before reading or persisting any event
  data, responding uniformly regardless of whether the underlying problem is
  a missing, unknown, or revoked credential.
- **FR-004**: System MUST reject publication identifying an archived
  application with a specific error and MUST persist no event in that case.
- **FR-005**: System MUST validate the published event type both against the
  global event-type catalog and against the authenticated application's own
  currently supported event types, rejecting an unsupported or unrecognized
  type with a specific, actionable error and persisting no event.
- **FR-006**: System MUST validate that the published payload is present and
  is a JSON object, rejecting any other shape with a specific error and
  persisting no event.
- **FR-007**: System MUST enforce a documented maximum request payload size
  and reject any request exceeding it with a specific error, persisting no
  event.
- **FR-008**: System MUST accept an optional, client-supplied idempotency key
  on a publish request, scoped to the authenticated application (the same
  key value used by two different applications MUST be treated
  independently).
- **FR-009**: System MUST, when a publish request supplies an idempotency key
  that the same application has used before with the same event type and
  payload, return the originally created event rather than creating a new
  one, and MUST NOT create any new delivery record or outbound delivery as a
  result of the repeated request.
- **FR-010**: System MUST reject, with a specific conflict error and no new
  event persisted, a publish request that reuses an idempotency key already
  used by the same application with a *different* event type or payload.
- **FR-011**: System MUST assign every accepted event a unique identifier and
  a creation timestamp, durably persist it associated with its publishing
  application before responding, and respond to the publish request with an
  acceptance response that does not wait for any delivery to be attempted.

**Subscription matching & delivery-record creation**

- **FR-012**: System MUST, for every accepted event, identify every webhook
  endpoint that: belongs to the event's own publishing application, is
  currently in an "active"/enabled status, is not owned by a currently
  archived application, and is currently subscribed to the event's type.
- **FR-013**: System MUST create exactly one delivery record per endpoint
  identified by FR-012, and MUST NOT create more than one delivery record for
  the same (event, endpoint) pair even if matching is attempted more than
  once (e.g. due to a retried background step).
- **FR-014**: System MUST NOT treat an accepted event that matches zero
  eligible endpoints as any kind of failure; the event remains accepted and
  persisted exactly as any other.
- **FR-015**: System MUST, when creating a delivery record, capture and
  persist the destination URL that was in effect for that endpoint at that
  moment, independent of any later change to the endpoint's own
  configuration (signing itself always uses the endpoint's current secret —
  see FR-026).

**Durable, asynchronous dispatch**

- **FR-016**: System MUST durably persist a delivery record before any
  attempt is made to hand its processing to the background queue.
- **FR-017**: System MUST ensure that a delivery record that has been
  durably persisted is not permanently lost even if the attempt to enqueue
  its background job fails at the moment of creation; it MUST remain
  discoverable and eventually be dispatched without requiring the original
  publish request to be resubmitted.
- **FR-018**: System MUST ensure that concurrent background workers do not,
  under normal (non-crash) operation, both send an outbound HTTP request for
  the same delivery record at the same time.
- **FR-019**: System MUST ensure that reprocessing a delivery record already
  in a terminal status (delivered or failed) — whether from a duplicate
  enqueue, an automatic job retry, or a worker race — results in no
  additional outbound HTTP request for that record.
- **FR-020**: System MUST provide at-least-once processing of every
  persisted delivery record (a worker crash or restart MUST NOT permanently
  strand an unprocessed record) and MUST NOT claim or rely on exactly-once
  HTTP delivery.
- **FR-021**: System MUST detect a delivery record left in "processing"
  past a documented staleness threshold (consistent with the request
  timeout of FR-024) and give it one further recovery attempt, capped at a
  hard maximum of 2 attempts in that delivery record's total lifetime (its
  original attempt plus this one recovery attempt) — never leaving it stuck
  indefinitely and never retrying it without limit, consistent with the
  constitution's requirement for an explicit, bounded retry/backoff policy.
  If that recovery attempt also goes stale in "processing" without a
  recorded outcome, the delivery record MUST instead be marked "failed"
  with a specific "outcome unknown (interrupted)" error category and MUST
  NOT be given a third attempt. A delivery record that is still
  legitimately within its staleness threshold MUST take no action and send
  no additional outbound request if the background job system's own job
  re-execution invokes its processing again — only a delivery record that
  has actually crossed the staleness threshold is eligible for a further
  attempt.

**Outbound HTTP delivery**

- **FR-022**: System MUST send exactly one outbound HTTP POST request per
  delivery-attempt, with a JSON request body containing at minimum the
  event's type and payload.
- **FR-023**: System MUST include, as request headers on every outbound
  delivery attempt, the event's identifier, the delivery's identifier, the
  event type, and the time the request was sent, in addition to the
  signature headers required by FR-026–FR-028.
- **FR-024**: System MUST enforce a documented connection timeout and a
  documented total-request timeout on every outbound delivery attempt, and
  MUST NOT automatically follow an HTTP redirect response from a
  destination.
- **FR-025**: System MUST record, for every delivery attempt: its outcome
  (delivered or failed), the HTTP response status when one was received, the
  response duration, the attempt timestamp, the completion timestamp, the
  destination URL actually used, and — for a failed outcome — a specific
  error category distinguishing at least an unsuccessful HTTP response from
  a network/timeout failure.

**Signing**

- **FR-026**: System MUST compute, for every outbound delivery attempt, an
  HMAC-SHA256 signature over the exact raw bytes of the request body
  combined with a signing timestamp, using the destination endpoint's
  current signing secret at the moment of sending.
- **FR-027**: System MUST send the computed signature, the signing
  timestamp, and an explicit signature-scheme version identifier as request
  headers on every outbound delivery, and MUST document the canonical
  signed-string format, header names, and scheme version so a receiver can
  independently reproduce and verify the signature.
- **FR-028**: System MUST document a verification time-window guidance for
  receivers (rejecting a signed request whose timestamp is older than the
  documented window) as part of the signature scheme, even though HookRelay
  itself does not enforce a receiver's verification behavior.
- **FR-029**: System MUST NOT include any endpoint's signing secret value —
  plaintext or encrypted — in any log output, error message, or API
  response, under any circumstance.
- **FR-030**: System MUST publish, in HookRelay's own developer
  documentation, a canonical signed-string example and a working, runnable
  signature-verification example that successfully verifies a real signed
  payload, replacing the existing documentation's current signature example
  (which signs only the raw body, with no timestamp and no scheme version).
  The documentation's description of event publishing MUST also be updated
  to no longer claim it is "simulated entirely in your browser" and that
  "nothing leaves your machine," since publishing is real as of this
  feature.
- **FR-031**: System MUST add a signing-secret value to WebhookEndpoint that
  is encrypted at rest (never stored as plaintext, decryptable only by the
  delivery pipeline), alongside its existing display-only hash and prefix
  fields; this is a narrow, explicitly documented amendment to Phase 4's
  FR-008, which previously only permitted a one-way hash. Both creating a
  new endpoint and rotating an existing endpoint's secret MUST populate
  this field with a newly generated, usable value. System MUST treat a
  webhook endpoint that has no usable signing-secret value in this new
  field as ineligible for delivery: its delivery is recorded as failed with
  a specific "secret needs rotation" diagnostic reason rather than ever
  being sent unsigned. Every endpoint created before this field existed has
  no usable value in it until its owner rotates its secret, and the
  Endpoints UI MUST visibly flag such an endpoint as needing rotation.

**Delivery persistence**

- **FR-032**: System MUST assign every delivery record a unique identifier
  and associate it with exactly one event and exactly one destination
  endpoint, both of which remain resolvable for the delivery record's entire
  lifetime even if the endpoint's own configuration later changes.
- **FR-033**: System MUST track each delivery record's status through, at
  minimum, "pending" (created, not yet picked up), "processing" (a worker is
  actively attempting it), "delivered" (succeeded), and "failed" (a terminal,
  unsuccessful outcome); "delivered" and "failed" are terminal, and a
  delivery record MUST NOT transition out of a terminal status.
- **FR-034**: System MUST record each individual delivery attempt (its own
  attempt number, destination URL used, response status, response duration,
  attempt timestamp, completion timestamp, and error category when
  applicable) as a distinct, separately retrievable record under its parent
  delivery, so that a delivery recovered per FR-021 shows every attempt it
  actually received, not only its latest one; a delivery's own current
  status and outcome fields always reflect its most recent attempt.
- **FR-035**: System MUST record an attempt's outcome (status, response
  status, duration, completion timestamp, and error category when
  applicable) atomically together as a single consistent update, so no
  attempt is ever left showing a successful outcome without its
  accompanying details or vice versa.
- **FR-036**: System MUST bound and truncate any destination response
  content retained for diagnostics to a documented maximum size, and MUST
  NOT retain an endpoint's signing secret or any authentication credential
  in any delivery or attempt record's diagnostic content.
- **FR-037**: System MUST ensure that a delivery record's and its attempts'
  historical destination data (FR-015, FR-025) and outcome data remain fully
  retrievable even after its destination endpoint's live configuration has
  since changed, been disabled, or been archived.

**Frontend integration**

- **FR-038**: The existing Events and Deliveries areas of the frontend MUST
  be updated to read (and, for publishing, write) through the real backend
  built in this feature instead of their current simulated demo data, while
  every other existing page not covered by this feature continues to
  function exactly as it does today.
- **FR-039**: System MUST allow an authorized dashboard user to view a list
  of real published events for their workspace's applications, open an
  individual event's full JSON payload and its resulting delivery records
  (explicitly showing when there are none), view a list of real delivery
  records with their current status, and open an individual delivery to see
  each attempt's HTTP response status, timing, and — for a non-delivered
  outcome — its specific failure reason.
- **FR-040**: System MUST allow an authorized dashboard user to publish a
  real test event, choosing one of their own applications and one event type
  it currently supports and supplying a payload, through the dashboard's
  existing workspace-authenticated session, and MUST then surface that
  event's resulting event/delivery records to the user, updating a
  currently open delivery's displayed status and outcome as they change
  without requiring a manual page refresh.
- **FR-041**: System MUST provide distinct, clear loading, error, and empty
  states for every Events and Deliveries view introduced or changed by this
  feature.
- **FR-042**: System MUST visibly and unambiguously label the existing
  Failed Deliveries and Overview pages, which remain on simulated demo data
  in this phase, so a user cannot mistake them for the now-real Events and
  Deliveries pages.

**Local integration test receiver**

- **FR-043**: System MUST provide a development-only HTTP receiver, isolated
  from any production deployment, capable of receiving an outbound delivery,
  capturing and displaying its headers and JSON body, independently
  verifying the received signature using the documented scheme (FR-027), and
  answering a configurable next response status (200, 400, 500, or 503) to a
  developer's choosing.
- **FR-044**: System MUST permit an endpoint destination pointing at the
  local test receiver to be registered, and to actually receive delivery
  attempts, only through a narrow, explicitly-scoped,
  development-environment-only amendment that applies at both registration
  time and delivery time — naming one or more specific, individually
  allow-listed receiver host(s), never a blanket private-network or
  non-HTTPS bypass — to the destination-safety check established in the
  prior phase (which otherwise rejects a non-HTTPS or private-network
  address outright). This amendment MUST have no effect in a
  production-configured environment — a destination that would otherwise be
  rejected as unsafe (FR-045) MUST still be rejected there, and every other
  destination — including HookRelay's own internal services (its API,
  database, and job queue) and any cloud metadata service — MUST remain
  unreachable even in a development environment, since the amendment names
  only the receiver's own host(s).

**SSRF & destination safety at delivery time**

- **FR-045**: System MUST re-validate a delivery's destination for safety
  immediately before every actual outbound connection — re-checking scheme,
  requiring HTTPS outside the development amendment of FR-044 (whose
  allow-listed host(s) alone may use HTTP and a private address), re-resolving
  the destination's hostname, and rejecting a resolved address that is
  loopback, private-use, link-local, multicast, reserved, or a known cloud
  metadata address — and MUST NOT rely solely on the validation already
  performed when the endpoint was registered or last edited.
- **FR-046**: System MUST ensure the actual outbound network connection is
  made to the same IP address that was just validated (not a different
  address a subsequent, separate DNS lookup might return), to prevent a
  time-of-check/time-of-use gap that could otherwise permit DNS rebinding.
- **FR-047**: System MUST reject any destination URL using a scheme other
  than `https` (or, solely within the FR-044 development amendment, `http`)
  and MUST NOT automatically follow a redirect to a different destination
  without that destination independently passing FR-045's checks.
- **FR-048**: System MUST apply the workspace- and application-scoped
  authorization already established in Phases 3–4 consistently to every
  endpoint, operation, and data access introduced by this feature — no code
  path introduced by this feature reads or writes another workspace's or
  application's events, delivery records, or endpoints.

**Application API key management**

- **FR-049**: System MUST allow an authorized dashboard user (via the
  existing workspace-authenticated session) to create a new, labeled API
  key for one of their own applications, generating its full plaintext
  value only at that moment and returning it exactly once, in the creation
  response.
- **FR-050**: System MUST store an API key only as a salted hash plus a
  non-sensitive display prefix, never plaintext, at rest, and MUST NOT
  return its plaintext value in any response other than the one that
  created it.
- **FR-051**: System MUST allow an application to hold more than one active
  API key simultaneously, each independently labeled, listed, and
  revocable, so a key can be rotated by creating a replacement before
  revoking the old one.
- **FR-052**: System MUST allow listing an application's API keys (label,
  prefix, created-at, revoked state — never plaintext) and revoking an
  individual key on demand; a revoked key MUST immediately and permanently
  stop authenticating any further publish request (FR-003), and revoking an
  already-revoked key MUST return a clear, non-destructive response rather
  than an error.
- **FR-053**: System MUST reject an attempt to create, list, or revoke an
  API key for an application belonging to a different workspace than the
  requester, responding as if that application does not exist.
- **FR-054**: The existing (currently mock) API Keys page MUST be updated to
  create, list, and revoke real, application-scoped API keys through this
  real backend instead of its current simulated demo data.

**Reliability semantics & observability**

- **FR-055**: System MUST document, in HookRelay's own developer-facing
  documentation and reflected in the dashboard's own UI copy, that delivery
  is at-least-once (never exactly-once), that a receiver is expected to
  deduplicate using the delivery identifier sent on every attempt, and the
  distinction between this feature's four separate deduplication concerns:
  event-publishing idempotency (FR-009–FR-010), unique delivery-record
  creation (FR-013), worker-execution deduplication (FR-018–FR-019,
  FR-021), and receiver-side idempotency (a receiver's own responsibility,
  outside HookRelay's control).
- **FR-056**: System MUST log every delivery attempt with structured,
  machine-parseable context sufficient to reconstruct its history without
  direct database access — at minimum the application, endpoint, event,
  attempt number, outcome, and error category when applicable — and MUST
  NOT include any signing secret, API key, or workspace token value in that
  log output, consistent with FR-029 and FR-036.
- **FR-057**: Automated tests MUST cover, at minimum: successful
  authenticated event publishing; publishing with a missing, revoked, or
  unrecognized credential; cross-workspace and cross-application isolation
  for events, delivery records, and API keys (a request for another
  workspace's or application's data is rejected, not silently empty);
  invalid event types and malformed/oversized payloads; event idempotency
  (including concurrent, repeated publish requests); subscription matching
  against disabled, archived, and non-subscribed endpoints; events with no
  eligible subscribers; event and delivery-record persistence; background
  job dispatch, including a simulated queue-submission failure; concurrent
  worker processing; stale "processing" recovery and the 2-attempt cap
  (FR-021); successful (2xx), unsuccessful (4xx/5xx), and
  network-failure/timeout outbound HTTP outcomes; signature generation and
  verification; SSRF protection against unsafe destinations, both at
  registration and at delivery time; creating, listing, and revoking
  application API keys; and the Events/Deliveries/API-Keys frontend
  integration. Every automated test exercising outbound HTTP delivery MUST
  mock it; no automated test may send a real request to any external
  destination.

### Key Entities

- **Event**: A single occurrence an application published to HookRelay.
  Attributes: a system-assigned unique identifier; event type (drawn from
  the global catalog, validated against the publishing application's
  supported set at publish time); JSON payload; an optional idempotency key
  (unique together with the publishing application); created-at timestamp.
  Belongs to exactly one Application (the one the publish credential
  identified), and transitively to that application's workspace.
- **Delivery**: One logical "this event should go to this endpoint" record.
  Attributes: a system-assigned unique identifier; status (pending,
  processing, delivered, or failed), reflecting its most recent attempt.
  Belongs to exactly one Event and exactly one WebhookEndpoint; unique per
  (event, endpoint) pair. Outlives changes to its destination endpoint's live
  configuration.
- **DeliveryAttempt**: One concrete try at sending a Delivery. Attributes: a
  system-assigned unique identifier; attempt number; the destination URL
  actually used; outcome (delivered or failed); HTTP response status (when
  received); response duration; attempt and completion timestamps; error
  category (when failed); a bounded, truncated diagnostic excerpt. Belongs
  to exactly one Delivery; a Delivery normally has exactly one, but may have
  a second if recovered per FR-021.
- **ApplicationApiKey**: A credential, scoped to exactly one Application,
  used to authenticate event-publishing requests on that application's
  behalf. Attributes: a system-assigned unique identifier; a non-sensitive
  label and prefix for display; a salted hash (never plaintext) at rest;
  created-at timestamp; revoked flag. The full plaintext value is shown
  exactly once, at creation. Belongs to exactly one Application, which may
  hold several, independently revocable keys at once.
- **WebhookEndpoint** *(existing entity, extended)*: Gains a new,
  encrypted-at-rest signing-secret value usable by the delivery pipeline
  (FR-031), in addition to its existing Phase 4 hash/prefix display fields;
  all other Phase 4 fields and behavior are unchanged.
- **Event-type catalog and Application's supported event types** *(existing
  entities, reused unchanged)*: Govern which event types a publish request
  and an endpoint subscription may use, exactly as established in Phase 4.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: An authorized application can publish an event and receive an
  acceptance response in under 500 milliseconds, regardless of how many or
  how slow its subscribed endpoints' destinations are.
- **SC-002**: 100% of repeated publish requests that reuse the same
  idempotency key, application, event type, and payload result in exactly
  one stored event and zero duplicate outbound deliveries, across
  sequential and concurrent repeats.
- **SC-003**: 100% of accepted events durably survive an application
  restart or background-worker crash occurring at any point between
  acceptance and final delivery outcome, with no event or delivery record
  silently lost.
- **SC-004**: 0 instances, across testing, of two outbound HTTP requests
  being sent for the same delivery record at the same time under normal
  (non-crash) concurrent worker operation.
- **SC-005**: 100% of destination requests to a loopback, private-use,
  link-local, multicast, reserved, or cloud-metadata address are blocked at
  the moment of actual outbound delivery, independent of whether that same
  address passed validation at registration time.
- **SC-006**: 0 instances, across testing, of a signing secret or
  authentication credential value appearing in a log entry, error message,
  or API response produced by this feature.
- **SC-007**: A developer can take HookRelay's published signing example,
  verify a real delivered webhook's signature with it, and get a correct
  accept/reject result on the first attempt, without needing any
  clarification beyond the published documentation.
- **SC-008**: An application owner can open the dashboard, publish a test
  event, and see its resulting delivery outcome (success or failure)
  reflected in the Deliveries view within 5 seconds of the destination
  actually responding, without a manual page refresh being required to
  eventually see it.
- **SC-009**: 100% of delivery attempts recorded in testing show status,
  response/error information, and timestamps that are internally
  consistent (no delivered attempt missing a response status, no failed
  attempt missing an error category), 0 delivery records are ever observed
  remaining in "processing" past their documented staleness threshold plus
  recovery window, and no delivery record in testing ever receives more
  than the 2-attempt cap defined in FR-021.
- **SC-010**: An application owner can create a new API key, publish an
  event with it, revoke it, and confirm a further publish attempt with the
  revoked key is rejected — all without needing outside help or
  documentation beyond the dashboard itself.

## Assumptions

- **Phases 3 and 4 are preserved and reused, not modified**, except for
  three narrow, explicit amendments, each resolved in Clarifications and
  called out in Requirements: (1) a new, additive, application-scoped API
  key credential (FR-002, FR-049–FR-054), alongside the existing workspace
  token, which is otherwise untouched; (2) a new, additive, encrypted-at-rest
  signing-secret storage field on WebhookEndpoint (FR-031); and (3) a
  narrow, development-only amendment to the existing destination-safety
  validator so the local test receiver can be registered at all (FR-044),
  with no change to that validator's behavior outside development. No other
  existing field, validation, status, or endpoint from Phases 3–4 changes
  behavior.
- **The event-type catalog is not extended in this phase.** The source
  description's illustrative example (`task.completed`) is not a real
  catalog entry; this specification's scenarios use the real, existing
  catalog (e.g. `order.created`, `payment.succeeded`) instead, and no new
  event types are introduced.
- **A delivery record's destination is a point-in-time snapshot captured at
  creation.** Each attempt is sent to the destination URL captured when the
  delivery record was created (not re-checked against the endpoint's live
  status before sending), while signing always uses the endpoint's
  *current* secret at the moment each attempt is actually sent. Only *new*
  delivery-record creation respects an endpoint's current eligibility.
- **"Reasonable" request and response limits are set as initial, documented
  defaults, not user-configurable in this phase**: a maximum published event
  payload size on the order of a few hundred kilobytes, and a bounded,
  truncated diagnostic excerpt (a few kilobytes) retained from a
  destination's response body — exact figures are an implementation detail
  for the planning phase, not a product decision requiring further
  clarification here.
- **Idempotency keys do not expire within this phase.** No automatic
  expiration or cleanup of idempotency-key records is specified; a future
  phase may add a retention policy without changing this phase's
  correctness guarantees.
- **The database-to-queue durability mechanism (e.g. a transactional outbox
  or an equivalent durable dispatch strategy) is a technical design decision
  deferred to the planning phase**, not specified here; this specification
  only requires the externally observable guarantee (FR-016–FR-021): no
  accepted delivery is permanently lost, every delivery's total attempts
  stay small and bounded, and no infrastructure beyond the project's
  existing PostgreSQL/Redis/Sidekiq is introduced to achieve it.
- **At-least-once, not exactly-once, is the delivery guarantee**, consistent
  with the constitution; a receiver is expected to deduplicate using the
  delivery identifier sent on every attempt, and this expectation is
  documented for integrators, not silently assumed.
- **This phase implements only the single initial delivery attempt plus the
  one bounded crash-recovery re-attempt of FR-021.** Configurable retry
  schedules, backoff, dead-letter handling, and manual or bulk replay are
  explicitly out of scope and left to a later phase, exactly as the source
  description states; FR-021 exists only to satisfy the explicit
  requirement that an event that actually reached its destination, but
  crashed before that was recorded, is not silently and permanently lost.
