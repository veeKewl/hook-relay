# Feature Specification: Webhook Endpoints & Event Subscriptions

**Feature Branch**: `002-webhook-endpoints`

**Created**: 2026-11-30

**Status**: Draft

**Input**: User description: "HookRelay Phase 4: allow authenticated users to register, configure, and manage webhook destination endpoints for their existing applications. Each endpoint belongs to an application, subscribes to selected event types, and receives a securely generated signing secret. Users manage event subscriptions, view/search/filter endpoints from the dashboard, manage signing secrets (generate, reveal once, rotate), and do all of this through the existing frontend, replacing today's mock endpoint data. Destination URLs must be validated for safety (HTTPS, no private/loopback/metadata addresses) at registration, with delivery-time re-validation called out as a separate, future concern. Excludes event ingestion, outbound delivery, retries, replay, and delivery logs/analytics — those are Phase 5+. Builds on the completed Phase 3 Application Management and workspace-token authentication."

## Clarifications

### Session 2026-11-30

- Q: How should an application's "supported event types" (the per-app subset of the event catalog) be determined in this phase? → A: Add an editable "supported event types" allow-list to the existing Application edit screen; each application can genuinely support a different subset of the global event-type catalog, and endpoint subscriptions are validated against it. A newly created application supports the full catalog by default until explicitly restricted.
- Q: Can a webhook endpoint move directly between any two of its three statuses (Active, Disabled, Archived), or must it pass through Disabled before being Archived? → A: Any status can transition directly to any other (Active ↔ Disabled, Active → Archived, Disabled → Archived, and Archived → Active), mirroring how Application already transitions directly between Active and Archived with no intermediate state required.
- Q: Can a Disabled or Archived endpoint still be edited (fields, subscriptions) and have its signing secret rotated, or must it be Active first? → A: Yes, always editable — a Disabled or Archived endpoint can still have its name/URL/description/subscriptions edited and its secret rotated at any time; only its status governs delivery eligibility, not editability. This is a deliberate difference from Application (which requires restoring an archived Application before it can be edited), since an endpoint's configuration may need correcting precisely while it is paused or retired.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Register a webhook endpoint (Priority: P1)

An application owner registers a destination URL for one of their
applications — giving it a name, the URL, an optional description, and an
initial set of event subscriptions — so HookRelay knows where that
application's future events should be sent.

**Why this priority**: Nothing else in this feature matters until an
endpoint can be created at all; this is the smallest slice that delivers
real configuration value and is the prerequisite for every other story here.

**Independent Test**: Can be fully tested by submitting a valid endpoint
registration for an existing application and confirming it is created,
persisted with a unique identifier and a signing secret, and immediately
retrievable — independent of edit, subscription-management, or secret-reveal
capability.

**Acceptance Scenarios**:

1. **Given** an existing active application with no endpoints yet, **When**
   the owner submits a valid name, HTTPS destination URL, optional
   description, and one or more subscribed event types drawn from that
   application's supported event types, **Then** a new endpoint is created
   with status "Active", a unique identifier, a generated signing secret,
   and created/updated timestamps, and it is immediately visible under that
   application.
2. **Given** a destination URL that is missing, malformed, uses a
   non-HTTP(S) scheme, uses plain HTTP, or resolves to a loopback,
   private, link-local, or cloud-metadata address, **When** the owner
   submits it, **Then** the system rejects the request with a specific,
   actionable error and creates no endpoint.
3. **Given** an endpoint name that is empty, whitespace-only, or
   excessively long, **When** it is submitted, **Then** the system rejects
   it with a specific field-level error and creates nothing.
4. **Given** a subscribed event type that is not in the owning
   application's supported event types, **When** the endpoint is submitted
   with it, **Then** the system rejects the request with a specific error
   naming the unsupported event type, and creates no endpoint.
5. **Given** an application that belongs to a different workspace than the
   requester, **When** the owner tries to register an endpoint under it,
   **Then** the system responds as if that application does not exist, and
   creates no endpoint.

---

### User Story 2 - Manage event subscriptions (Priority: P1)

An application owner adds or removes the event types a specific endpoint
receives, without having to recreate or replace the endpoint itself, so the
endpoint's subscriptions can evolve independently as the owner's needs
change.

**Why this priority**: An endpoint with the wrong (or no) subscriptions is
not usable; subscription management is the second most critical capability
after registration and is itself independently valuable once an endpoint
exists.

**Independent Test**: Can be fully tested by creating an endpoint, adding
and removing individual event-type subscriptions, and confirming the
endpoint's current subscription set is always accurate — independent of
list/search or secret-management capability.

**Acceptance Scenarios**:

1. **Given** an existing endpoint subscribed to `task.created`, **When**
   the owner adds a subscription to `task.updated` (also supported by the
   owning application), **Then** the endpoint is subscribed to both event
   types without any other configuration changing.
2. **Given** an endpoint subscribed to `task.created` and `task.updated`,
   **When** the owner removes the `task.created` subscription, **Then**
   the endpoint retains only `task.updated`, and no other endpoint's
   subscriptions are affected.
3. **Given** an endpoint already subscribed to `task.created`, **When**
   the owner attempts to subscribe it to `task.created` again, **Then**
   the system rejects the duplicate subscription with a clear,
   non-destructive response rather than creating a second record.
4. **Given** an endpoint's current subscriptions, **When** the owner views
   the endpoint, **Then** every currently subscribed event type is listed
   accurately and in full.
5. **Given** an event type that an application's supported set no longer
   includes, **When** the owner views an endpoint that was previously
   subscribed to it, **Then** that existing subscription remains visible
   (it is not silently deleted), but it cannot be re-added to a different
   endpoint of that application once removed.

---

### User Story 3 - View, search, and manage endpoints (Priority: P1)

An application owner manages all of their registered endpoints from the
existing dashboard — listing them, viewing full details, editing
configuration, enabling/disabling them, and archiving ones no longer
needed — with the ability to search and filter as the number of endpoints
grows.

**Why this priority**: Once endpoints and subscriptions can be created, the
next most critical capability is finding, reviewing, and maintaining them
over time; this is the home base every other endpoint action is launched
from, mirroring how the Applications list already works.

**Independent Test**: Can be fully tested by seeding several endpoints
(active, disabled, and archived, across applications) and confirming the
list reflects them accurately, that search/filtering narrows results
correctly, and that edit/enable/disable/archive each take effect and
persist — independent of subscription or secret-management capability.

**Acceptance Scenarios**:

1. **Given** a workspace with multiple endpoints across several
   applications, **When** the owner opens the main Endpoints page, **Then**
   every endpoint belonging to that workspace is shown with its name,
   owning application, destination URL, active/disabled status, subscribed
   event types, and created/updated timestamps, and no endpoint from
   another workspace appears.
2. **Given** endpoints named "Primary Webhook" and "Backup Relay", **When**
   the owner searches for "primary", **Then** only "Primary Webhook" is
   shown; filtering by application or by status (Active/Disabled/Archived)
   narrows the list accordingly, and a search or filter that matches
   nothing shows a clear empty state rather than an error.
3. **Given** an existing active endpoint, **When** the owner edits its
   name, destination URL, or description to new valid values, **Then** the
   endpoint reflects the new values, its "updated" timestamp advances, and
   its identifier, signing secret, and creation timestamp do not change.
4. **Given** an active endpoint, **When** the owner disables it, **Then**
   its status becomes "Disabled", it is excluded from the application's
   list of endpoints eligible to receive future event delivery, it still
   appears in the full endpoint list and its detail view, and the owner
   can re-enable it at any time to restore its active status.
5. **Given** an endpoint the owner no longer needs, **When** the owner
   archives it, **Then** it is excluded from default/active views and from
   any future event delivery, while its full configuration and history
   remain retrievable; archiving an already-archived endpoint returns a
   clear, non-destructive response instead of an error, and an archived
   endpoint must be confirmed via a dialog before the action is taken.
6. **Given** an endpoint belongs to a specific application, **When** the
   owner opens that application's own detail view, **Then** the
   endpoint appears in that application's list of endpoints alongside its
   status and subscribed event types.

---

### User Story 4 - Manage webhook signing secrets (Priority: P2)

An application owner retrieves a newly generated signing secret exactly
once at creation (or rotation) time, and can rotate an endpoint's secret
later, so a receiving system can eventually verify that webhook requests
genuinely came from HookRelay.

**Why this priority**: Signing secrets matter once an endpoint already
exists to attach them to; the endpoint is usable for configuration purposes
without this story, but no real integration can trust it without a secret
it can manage and rotate.

**Independent Test**: Can be fully tested by creating an endpoint,
confirming its secret is revealed once and never again in plaintext via the
standard API, and rotating the secret to confirm a new one is generated and
revealed exactly once — independent of subscription or list/search
capability.

**Acceptance Scenarios**:

1. **Given** a newly registered endpoint, **When** the owner views the
   creation response, **Then** the full plaintext signing secret is shown
   exactly once; retrieving the same endpoint afterward through any
   standard read (list, detail, edit response) never includes the
   plaintext secret, showing only a masked indicator (e.g. a prefix and
   "last rotated" timestamp) that a secret exists.
2. **Given** an existing endpoint, **When** the owner requests secret
   rotation, **Then** a new cryptographically secure secret is generated
   and shown exactly once in that response, the previous secret is
   immediately invalidated for all future use, and the endpoint's
   "last rotated" timestamp updates; the system clearly documents that
   future deliveries will be signed with the new secret only.
3. **Given** a rotation request, **When** the owner is asked to confirm
   it, **Then** the confirmation dialog explains that the previous secret
   will stop working for verification immediately.
4. **Given** any application or server error is raised while handling an
   endpoint (validation failure, not-found, rate limiting, or an
   unexpected error), **When** the error is logged or returned to the
   client, **Then** no signing secret value (plaintext or hashed) ever
   appears in the error message, response body, or log output.

---

### User Story 5 - Restrict which event types an application supports (Priority: P3)

An application owner edits which event types from HookRelay's global event
catalog their application genuinely supports, so that endpoint
subscriptions for that application can only be set to events the
application actually produces.

**Why this priority**: This refines and constrains Stories 1–2 but is not
required for them to deliver value — a new application supports the full
catalog by default, so endpoints can be registered and subscribed
immediately; this story adds precision once an owner wants to narrow that
default.

**Independent Test**: Can be fully tested by editing an existing
application's supported event types, removing one, and confirming it can no
longer be chosen for a new or existing endpoint subscription on that
application, while unaffected applications keep their own full or
previously configured set — independent of endpoint registration or
subscription-removal capability.

**Acceptance Scenarios**:

1. **Given** a newly created application, **When** the owner has not yet
   configured its supported event types, **Then** it supports every event
   type in the global catalog by default.
2. **Given** an application's supported event types, **When** the owner
   removes `payment.succeeded` from the set, **Then** `payment.succeeded`
   can no longer be chosen when creating a new endpoint or adding a new
   subscription for that application, while any endpoint already
   subscribed to it keeps that existing subscription unchanged (per User
   Story 2, Scenario 5).
3. **Given** two applications in the same workspace, **When** the owner
   edits one application's supported event types, **Then** the other
   application's supported event types are completely unaffected.

---

### Edge Cases

- What happens when a request to create, edit, enable/disable, archive,
  rotate a secret for, or subscribe/unsubscribe an endpoint is not
  authenticated, or is authenticated but not resolved to any workspace? →
  Rejected before any endpoint data is read or written; no such capability
  is reachable without a valid, workspace-scoped credential.
- What happens when an endpoint name collides with another endpoint's name
  under the same application? → Allowed; endpoint names are not required
  to be unique (unlike application names), since the destination URL is the
  functionally distinguishing field, but each endpoint still has its own
  unique identifier.
- What happens when a destination URL is provided with a redirect target,
  an IPv6 loopback/private/link-local address, or a hostname that could
  resolve differently at delivery time than at registration time (DNS
  rebinding)? → Registration-time validation rejects what it can detect
  from the submitted URL/hostname at that moment, but this specification
  explicitly documents that the same safety checks (scheme, HTTPS, private/
  loopback/link-local/metadata-address ranges, redirect targets, and
  re-resolved DNS) MUST be repeated again immediately before every actual
  outbound delivery attempt in a later phase, since registration-time
  validation alone cannot guarantee safety at delivery time.
- What happens when an endpoint's owning application is archived? → The
  endpoint and its subscriptions remain intact and viewable, but the
  endpoint is treated as ineligible for future event delivery for as long
  as its owning application stays archived, the same as a disabled
  endpoint; no endpoint data is deleted as a side effect.
- What happens when two users in the same workspace edit the same endpoint
  or its subscriptions at nearly the same time? → The later write wins; no
  data corruption, partial writes, or duplicate subscription rows occur.
- What happens when an endpoint is archived and a new endpoint reuses the
  same destination URL? → Allowed; destination URLs are not required to be
  unique across endpoints, since multiple active endpoints (or an archived
  one and a new one) may legitimately point at the same receiver.
- What happens to in-progress endpoint, subscription, or secret-rotation
  operations if the system restarts or crashes mid-operation? → No
  partially-created endpoint, partially-applied subscription change, or
  partially-rotated secret is ever visible; an operation either fully
  completes and persists, or has no visible effect.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: System MUST allow an authenticated, workspace-scoped user to
  register a new webhook endpoint under one of their own applications by
  providing a name, a destination URL, an optional description, an initial
  active/disabled status, and zero or more initial event-type subscriptions.
- **FR-002**: System MUST validate an endpoint name as required (not empty
  or whitespace-only) and within a reasonable length bound; endpoint names
  need not be unique.
- **FR-003**: System MUST validate a destination URL at registration and
  edit time: well-formed, using the `https://` scheme only, and not
  resolving to a loopback, private-use, link-local, or known cloud
  metadata-service address; a URL failing any of these checks MUST be
  rejected with a specific, actionable error and no endpoint or edit is
  persisted.
- **FR-004**: System MUST document, in this specification and carried
  forward into later-phase delivery design, that the URL safety checks in
  FR-003 MUST be re-executed in full immediately before every actual
  outbound delivery attempt (not only at registration/edit time), since a
  destination can change what it resolves to after registration.
- **FR-005**: System MUST assign every endpoint a unique identifier, an
  initial status of "Active" (unless the creator explicitly sets it
  disabled), and created/updated timestamps at creation time, none of which
  the user can set directly.
- **FR-006**: System MUST reject endpoint creation or edits that fail
  validation with a specific, field-level, actionable error, and MUST
  persist no partial record when validation fails.
- **FR-007**: System MUST reject an attempt to register an endpoint under,
  or otherwise access an endpoint belonging to, an application that does
  not exist or that belongs to a different workspace than the requester,
  responding identically ("not found") in both cases.
- **FR-008**: System MUST generate a cryptographically secure, high-entropy
  signing secret for every endpoint at creation time, store it only as a
  salted hash (never in plaintext or reversibly encrypted) at rest, and
  return the plaintext secret in the API response exactly once, at the
  moment of creation.
- **FR-009**: System MUST never include an endpoint's plaintext or hashed
  signing secret in any standard read response (list, detail, or edit
  confirmation); such responses MAY include a non-sensitive indicator (for
  example a secret prefix and a "last rotated" timestamp) that a secret
  exists.
- **FR-010**: System MUST allow rotating an endpoint's signing secret on
  demand regardless of its current status (Active, Disabled, or Archived),
  generating a new cryptographically secure secret, immediately
  invalidating the previous secret for any future verification use, and
  returning the new plaintext secret exactly once in the rotation response.
- **FR-011**: System MUST NOT include any signing secret value, plaintext
  or hashed, in any log output or error message under any circumstance,
  including validation failures, not-found responses, and unexpected
  errors.
- **FR-012**: System MUST maintain a global catalog of event types (e.g.
  `task.created`, `order.created`, `payment.succeeded`), each identified by
  a `resource.action`-style name.
- **FR-013**: System MUST associate each application with the subset of
  the global event-type catalog it supports ("supported event types"); a
  newly created application supports the full catalog by default, and its
  owner MAY narrow that set via the existing application configuration
  screen.
- **FR-014**: System MUST allow subscribing an endpoint only to event
  types that are currently in its owning application's supported event
  types; a request to subscribe to any other event type MUST be rejected
  with a specific error naming the unsupported type.
- **FR-015**: System MUST allow adding and removing individual event-type
  subscriptions on an existing endpoint without requiring any other field
  of the endpoint to be resubmitted, and MUST reject an attempt to add a
  subscription that endpoint already has with a clear, non-destructive
  response (not a generic error).
- **FR-016**: System MUST retain an endpoint's existing subscription to an
  event type even if that event type is later removed from its owning
  application's supported set; such a subscription MAY be removed by the
  owner but MUST NOT be re-addable to any endpoint of that application
  unless the event type is restored to the application's supported set.
- **FR-017**: System MUST allow listing all endpoints belonging to the
  requester's workspace (across all of the workspace's applications), and
  MUST NOT include any endpoint belonging to a different workspace under
  any circumstance.
- **FR-018**: System MUST allow the endpoint list to be searched by name
  (partial match) and filtered by owning application and by status
  (Active/Disabled/Archived).
- **FR-019**: System MUST return the endpoint list incrementally (in
  bounded pages, loaded as the user scrolls), consistent with how the
  existing application list is returned, rather than as a single response
  containing every endpoint in the workspace.
- **FR-020**: System MUST allow viewing the full details of a single
  endpoint the requester's workspace owns, including its name, owning
  application, destination URL, description, active/disabled status,
  subscribed event types, non-sensitive secret indicator, and
  created/updated timestamps.
- **FR-021**: System MUST allow editing an endpoint's name, destination
  URL, description, and active/disabled status, re-validating the new
  values exactly as on creation; editing is permitted regardless of the
  endpoint's current status (Active, Disabled, or Archived) — unlike
  Application, an endpoint does not need to be restored before it can be
  edited.
- **FR-022**: System MUST allow disabling an active endpoint and
  re-enabling a disabled endpoint; a disabled endpoint MUST be excluded
  from the set of endpoints eligible for future event delivery while
  remaining fully visible and editable.
- **FR-023**: System MUST allow archiving an endpoint, which excludes it
  from default/active views and from future event delivery eligibility
  without deleting or altering its historical data (configuration,
  subscriptions, and secret-rotation history), mirroring how application
  archiving already behaves; archiving an already-archived endpoint MUST
  return a clear, non-destructive response rather than a generic error.
  Status transitions are not required to pass through an intermediate
  state: an endpoint MAY move directly between any two of its three
  statuses (Active, Disabled, Archived), including archiving a currently
  Active endpoint directly and restoring an Archived endpoint directly
  back to Active.
- **FR-024**: System MUST treat every endpoint belonging to an archived
  application as ineligible for future event delivery for as long as that
  application stays archived, without altering the endpoint's own
  active/disabled status or data.
- **FR-025**: System MUST require every endpoint- and subscription-related
  request (view, create, edit, enable/disable, archive, rotate secret,
  subscribe, unsubscribe, search) to be authenticated and resolved to
  exactly one workspace before any endpoint data is accessed; no such
  capability is reachable by an unauthenticated request.
- **FR-026**: System MUST display an endpoint under its owning
  application's own detail view, in addition to the main Endpoints page.
- **FR-027**: The existing Endpoints area of the frontend MUST be updated
  to read and write through the real endpoint-management backend instead
  of its current local mock data, while every other existing page (Events,
  Deliveries, Failed Deliveries, API Keys, Documentation, Settings) MUST
  continue to function exactly as it does today against the existing mock
  data layer, unaffected by this change.
- **FR-028**: The frontend MUST provide create/edit forms with application
  selection, an event-subscription multiselect limited to the owning
  application's supported event types, input validation, an endpoint
  detail view, enabled/disabled controls, confirmation dialogs for
  destructive or trust-affecting actions (archive, secret rotation),
  loading and error states, success notifications, and empty states for
  the list, search, and filter views.
- **FR-029**: Every behavior in this specification MUST be covered by
  automated tests, including at minimum: successful endpoint creation,
  destination-URL validation rejection (unsafe scheme, private/loopback/
  metadata address), cross-workspace isolation, event-subscription
  add/remove/duplicate handling, unsupported-event-type rejection,
  enable/disable and archive/restore-eligibility behavior, signing-secret
  generation/reveal-once/rotation and secret-leak prevention, and
  application-level supported-event-type configuration.

### Key Entities

- **WebhookEndpoint**: Represents a destination HookRelay will send a
  specific application's events to, once outbound delivery exists.
  Attributes: a system-assigned unique identifier; name (required, not
  unique); destination URL (required, HTTPS-only, validated at
  registration); description (optional, free text); status (Active,
  Disabled, or Archived); a signing secret (stored only as a salted hash,
  plus a non-sensitive prefix and a last-rotated timestamp for display);
  created-at and updated-at timestamps. Belongs to exactly one Application,
  and transitively to that application's workspace.
- **EventSubscription**: Represents one event type a specific endpoint
  receives. Attributes: the event type name; created-at timestamp.
  Belongs to exactly one WebhookEndpoint; the pairing of endpoint and event
  type is unique (no duplicate subscriptions).
- **EventType**: A global, system-defined catalog entry identifying a kind
  of event (e.g. `task.created`, `payment.succeeded`) using a
  `resource.action` naming convention. Not created or edited by users in
  this feature.
- **Application** *(existing entity, extended)*: Gains an association to
  the subset of the global EventType catalog it supports ("supported event
  types"), editable by its owner; defaults to the full catalog for a newly
  created application. All other Phase 3 behavior and fields are
  unchanged.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A user can register a new webhook endpoint, with at least one
  event subscription, and see it appear in their endpoint list in under 2
  seconds.
- **SC-002**: A user can locate a specific endpoint, by name or by owning
  application, in a workspace holding 500+ endpoints in under 10 seconds
  using search/filter, and the list remains smooth and responsive while
  scrolling regardless of how many endpoints the workspace holds.
- **SC-003**: 100% of destination URLs using a non-HTTPS scheme, or
  resolving to a loopback, private-use, link-local, or cloud
  metadata-service address, are rejected at registration and edit time,
  with zero such URLs ever persisted.
- **SC-004**: 0 instances, across testing, of a signing secret's plaintext
  value appearing anywhere other than the single creation or rotation
  response that generated it (no list/detail response, log entry, or error
  message ever contains it).
- **SC-005**: 0 instances, across testing, of a user viewing, editing,
  subscribing, archiving, or rotating the secret of an endpoint that
  belongs to a different workspace.
- **SC-006**: 100% of duplicate-subscription attempts and
  unsupported-event-type subscription attempts are rejected with a
  specific, actionable error, resulting in zero persisted or
  partially-persisted changes.
- **SC-007**: 100% of endpoint, subscription, and secret-rotation history
  (including for disabled and archived endpoints) survives a full
  application restart with no data loss.
- **SC-008**: 95% of first-time users successfully register their first
  webhook endpoint, including at least one event subscription, without
  needing outside help.

## Assumptions

- **Phase 3 is preserved and reused, not modified.** This feature reuses
  the existing workspace-token authentication, workspace isolation
  pattern, API conventions, and Application model exactly as Phase 3 left
  them; the only change to an existing entity is the additive
  "supported event types" association on Application (Assumption below),
  which does not alter any existing Application field, validation, or
  endpoint.
- **Endpoints follow the same archive-only lifecycle as applications,
  with one deliberate difference.** "Archive" is the only
  non-reversible-looking lifecycle transition short of true deletion in
  this feature; there is no hard-delete capability for endpoints,
  mirroring how applications already behave, so historical configuration
  and secret-rotation history are always retained. Unlike Application,
  however, an endpoint does not need to be restored to Active before it
  can be edited or have its secret rotated — editing and rotation are
  always available regardless of status (per the Clarifications
  section), since correcting a paused or retired endpoint's configuration
  is a common, legitimate need.
- **An endpoint's eligibility for future delivery is derived, not a
  separate stored flag.** "Eligible for delivery" = status is Active AND
  its owning application is not archived; this feature only establishes
  that eligibility rule as configuration state — it does not perform any
  actual delivery, since delivery itself is out of scope (Phase 5).
- **A newly created application supports the full global event-type
  catalog by default.** Narrowing that set is an explicit, optional action
  an owner takes via the existing Application edit screen (per the
  Clarifications section); this keeps endpoint registration and
  subscription usable immediately for any application, without requiring
  catalog configuration first.
- **The global event-type catalog itself is system-defined, not
  user-managed, in this feature.** Users choose subsets of it (per
  application, per endpoint subscription) but cannot create, rename, or
  delete catalog entries; managing the catalog's own contents is a
  separate, future concern.
- **Secret rotation invalidates the previous secret immediately, with no
  overlap/grace period.** This is the simplest, safest default consistent
  with the constitution's non-negotiable webhook-security principle; a
  grace-period rotation model is not in this feature's scope.
- **Destination-URL safety validation is necessarily incomplete at
  registration time.** This feature validates what is knowable from the
  submitted URL at that moment (scheme, literal/resolved address at
  validation time); it explicitly cannot guarantee a URL will still be
  safe at the time of an actual future delivery (DNS rebinding, a
  redirect, or a hostname repointed after registration), which is why
  FR-004 requires the same checks to be repeated at delivery time in a
  later phase.
- **No real outbound HTTP requests are made by this feature.** Destination
  URL validation performed here is limited to parsing, scheme checking,
  and DNS/IP-range inspection — it never issues a request to the
  destination itself; actually connecting to a destination begins in
  Phase 5.
