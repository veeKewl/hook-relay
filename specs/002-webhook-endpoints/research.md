# Research: Webhook Endpoints & Event Subscriptions

Phase 0 output for `/speckit-plan`. Each decision below resolves a design
question the spec deliberately left at the behavior level, or a question
raised by extending Phase 3's established patterns to two new resources.

## 1. Identifier strategy for WebhookEndpoint and EventSubscription

**Decision**: UUID primary keys (`id: uuid`, `gen_random_uuid()`), identical
to `workspaces`/`applications` (see `specs/001-application-management/research.md`
§1).

**Rationale**: Consistency with the one identifier strategy already
established in this codebase; the same enumeration-prevention rationale
applies (FR-007's "respond identically to not-found and cross-workspace").

**Alternatives considered**: None re-litigated — this is a direct
continuation of an already-made decision, not a new one.

## 2. Destination-URL safety validation at registration time

**Decision**: At registration/edit time, validate only what is knowable
*without* a network call:

1. The URL parses as well-formed and uses the `https://` scheme (reject
   anything else, including bare hostnames, `http://`, `ftp://`, `ws://`,
   `javascript:`, etc.).
2. If the hostname is a literal IP address (v4 or v6, including bracketed
   IPv6), parse it with Ruby's `IPAddr` and reject it if `.loopback?`,
   `.link_local?`, or `.private?` is true (this already covers the common
   IPv4 cloud-metadata address `169.254.169.254`, since `169.254.0.0/16` is
   link-local, and AWS/GCP's IPv6 metadata ULA ranges, since `fc00::/7` is
   `.private?`).
3. If the hostname is a domain name (not a literal IP), reject it if it
   exactly matches, or is a subdomain of, a small fixed denylist of
   known-dangerous names: `localhost`, `metadata.google.internal`,
   `metadata.goog`.
4. **No DNS resolution is performed at this step.** A domain name that is
   not on the denylist is accepted at this stage even if it currently
   resolves (or could later resolve, including via DNS rebinding) to a
   private/loopback/metadata address.

**Rationale**: Step 4 is a deliberate, spec-mandated limitation (FR-004),
not an oversight: resolving DNS at registration time would (a) require a
real network call this feature explicitly must not make, (b) make model
validation non-deterministic and environment-dependent in tests
(WebMock-incompatible), and (c) still not actually close the DNS-rebinding
gap, since a name validated as safe at registration can be repointed before
delivery regardless. The constitution's non-negotiable safe-request layer
(Principle VI) already scopes full IP (re-)resolution to the point of an
actual outbound connection, which this feature never makes. What this
feature *can* usefully guarantee — scheme, literal-IP range checks, and a
denylist of the most common internal/metadata hostnames — is implemented
now; the full check is repeated at delivery time in Phase 5 as FR-004
requires.

**Alternatives considered**: Resolve DNS and check the resolved IP at
registration time (rejected: real network call in validation, flaky/
environment-dependent tests, and a false sense of security since the
resolution could differ by delivery time anyway — the exact DNS-rebinding
problem FR-004 calls out). Defer all URL safety checking to Phase 5
(rejected: spec requires rejecting the clearly-unsafe cases — bad scheme,
literal private/loopback IPs — at registration, per User Story 1 scenario 2
and FR-003).

## 3. Signing secret generation and storage

**Decision**: Generate `"whsec_" + SecureRandom.hex(24)` (a 48-hex-char
secret after the prefix). Store only `BCrypt::Password.create(secret)` in a
`signing_secret_digest` column, plus a non-sensitive
`signing_secret_prefix` (the literal `"whsec_"` plus the secret's first 8
hex characters, e.g. `"whsec_a1b2c3d4"`) for display, and a
`secret_rotated_at` timestamp. The plaintext secret is returned in the JSON
response body exactly once — on the create and rotate-secret actions — and
is never persisted, logged, or returned again.

**Rationale**: `bcrypt` (`~> 3.1.7`) is already a `Gemfile` dependency
(installed for Rails' `has_secure_password` support, previously unused in
this codebase) — using it directly satisfies the constitution's
non-negotiable "stored only as a salted hash" requirement (Principle VI)
with no new dependency. The `whsec_`-prefixed format matches common webhook
provider conventions and gives the UI something safe and recognizable to
display without the full secret. A separate `_prefix` column (rather than
deriving a prefix from the hash) is needed because a bcrypt digest cannot be
reversed or partially decoded for display.

**Alternatives considered**: `Digest::SHA256` (unsalted) hash (rejected:
constitution explicitly requires a *salted* hash; SHA-256 alone is
vulnerable to precomputation given the fixed `whsec_` prefix format).
Reversible encryption (`ActiveRecord::Encryption`) (rejected: constitution
explicitly rules out "reversibly encrypted" storage for this exact class of
secret). Storing the full secret only in a one-time cache (e.g. Redis, TTL)
for later reveal (rejected: no Redis use case justifies introducing one
here, and it would mean the plaintext secret briefly exists in two stores
instead of zero after the initial response — strictly worse for FR-011).

## 4. Event-type catalog representation

**Decision**: The global event-type catalog is a plain Ruby constant —
`EventType::CATALOG` — reusing **exactly** the 8 event-type strings already
hardcoded in the existing frontend mock engine (`order.created`,
`order.updated`, `order.cancelled`, `payment.succeeded`, `payment.failed`,
`invoice.paid`, `customer.created`, `subscription.updated`;
`frontend/src/lib/types.ts`). It is not a database table. Each
`Application` gains a nullable `supported_event_types: text[]` column:
`NULL` means "supports the full catalog" (the default for every newly
created application, satisfying User Story 5 scenario 1 without needing to
enumerate the catalog at creation time or backfill existing rows if the
catalog ever grows); a non-null array is the explicit, owner-configured
subset. `EventSubscription#event_type` is validated against
`EventType.supported_by?(application)` (which returns the full catalog when
the application's column is `NULL`) rather than against the raw catalog
directly.

**Rationale**: The brief's Phase 4 example event types (`task.*`,
`booking.*`) were illustrative, not a requirement to expand the catalog;
the existing Events/Deliveries mock pages (explicitly out of this feature's
scope, FR-027) already reference exactly these 8 strings as the only event
types that exist anywhere in the running application today, so reusing them
is the only choice that doesn't introduce event types nothing can ever
produce or display. A `NULL`-means-"everything" column is simpler than
either (a) writing the full catalog into every application row at creation
time (breaks the moment the catalog gains a 9th entry — every existing row
would need a backfill to stay "fully supported") or (b) a separate
`application_event_types` join table (more moving parts for a list that, in
this feature, only the catalog's ~8 fixed strings can ever populate).

**Alternatives considered**: A real `event_types` database table (rejected:
Principle X — no feature in this phase or the next needs to create, rename,
or delete a catalog entry at runtime; a Ruby constant is simpler and exactly
as correct until that need exists). Expanding the catalog with the brief's
illustrative `task.*`/`booking.*` names (rejected: those event types would
have zero producers or consumers anywhere in the current mock or real data,
pure speculative scope).

## 5. Status state-machine simplification (vs. Application)

**Decision**: `WebhookEndpoint#status` is a plain three-value enum
(`active`/`disabled`/`archived`) with **no** asymmetric transition guards:
any status may be set to any other status through the single `update`
action, exactly like any other field. There is no `archive!`/`restore!`
pair of model methods and no "must restore before editing" rule (per the
Clarifications section).

**Rationale**: This directly follows from the two clarification answers
recorded in `spec.md`: transitions are unrestricted, and editing/secret
rotation are always available regardless of status. Phase 3's
`Application#archive!`/`restore!` exist because that model has *asymmetric*
rules (archiving excludes a name from the uniqueness check; restoring
re-validates it; editing is blocked while archived) — none of which apply
to `WebhookEndpoint` (names aren't unique, so there's no uniqueness
interaction with status at all). Implementing the same two-method pattern
here anyway would be exactly the unnecessary parallel structure Principle
X/AGENTS.md ask to avoid when the underlying need isn't actually the same.

**Alternatives considered**: Mirror `Application`'s `archive!`/`restore!`
methods and "must restore first" rule for consistency's sake (rejected: the
spec's own clarifications explicitly chose the opposite behavior for
endpoints; forcing symmetry with Application here would contradict the
spec).

## 6. Endpoint and subscription resource shape & routing

**Decision**: `WebhookEndpoint` is a flat, top-level resource —
`/api/v1/endpoints` — not nested under `/api/v1/applications/:id/endpoints`;
`application_id` is a required field in the create payload and an optional
filter query param on the index action (exactly like `environment` already
is for Applications). `EventSubscription` is addressed by its own UUID
`id`, not by the event-type string, under
`/api/v1/endpoints/:endpoint_id/event_subscriptions`.

**Rationale**: A flat resource matches User Story 5's "application
selection" as a field in a single create form (the frontend's mental model
is "create an endpoint, pick its application," not "navigate into an
application, then create its endpoint") and lets the main Endpoints page and
an application's own detail view share one `listEndpoints` query function
differing only by filter, exactly mirroring Applications' existing `q`/
`status`/`environment` filter pattern. Addressing a subscription by its own
id (rather than `.../event_subscriptions/task.created`) avoids a real Rails
routing pitfall: by default, Rails treats a trailing `.xxx` in a URL segment
as a format extension, so an event type containing a dot (`task.created`)
in the last path segment would have `created` parsed as the request format
unless every such route added an explicit, easy-to-forget regex constraint.
Giving `EventSubscription` its own id sidesteps that class of bug entirely
and is also more consistent with how every other resource in this API is
addressed.

**Alternatives considered**: Nested `/api/v1/applications/:id/endpoints`
(rejected: doesn't match the single-form UX, and every other read/write
would need the application id in two places — the URL and, for filtering
the main Endpoints page across applications, a separate unnested route
anyway). Event type as the subscription's URL key with a routing constraint
(rejected: works, but adds a recurring "don't forget the dot constraint"
footgun for no benefit over addressing by id).

## 7. Shared cursor-pagination concern

**Decision**: Extract the cursor-encode/decode/limit-clamp logic currently
inline in `Api::V1::ApplicationsController` into a new
`Api::V1::Concerns::CursorPaginatable` controller concern, and have both
`ApplicationsController` and the new `EndpointsController` include it.

**Rationale**: AGENTS.md: "Don't add abstractions ... until there are at
least two concrete use cases that need them." Phase 3 had exactly one list
endpoint, so the logic correctly stayed inline per that same guideline. This
feature adds the list endpoint's second real use site (`GET
/api/v1/endpoints`), which is the threshold the guideline itself names —
extracting now (rather than copy-pasting a second, inevitably-drifting
copy) is the point at which doing so stops being premature.

**Alternatives considered**: Duplicate the ~15 lines into
`EndpointsController` (rejected: the two copies would silently diverge the
first time either list's cursor format or limit bounds change — the
duplication-rot Principle II warns about once a second real call site
exists). Adopt a pagination gem (rejected: see Complexity Tracking in
`plan.md` — unjustified new dependency for logic that already works).

## 8. Exposing the event-type catalog to the frontend

**Decision**: Add one new read-only endpoint, `GET /api/v1/event_types`,
returning `{ "data": ["order.created", ...] }` (the full `EventType::CATALOG`
constant, unfiltered — it is global, not workspace- or application-scoped),
behind the same workspace authentication as every other endpoint. The
frontend's endpoint-creation form and the application's supported-event-
types editor both fetch this once (cached by TanStack Query) rather than
hardcoding the list a second time in TypeScript.

**Rationale**: The catalog already exists as a literal list in
`frontend/src/lib/types.ts` for the *mock* engine's own use (unaffected,
FR-027) and would now also need to exist, identically, as the backend's
source of truth (research.md §4). Hardcoding it a third time in a new
frontend module risks the two lists drifting (e.g. a future catalog change
applied to the Ruby constant but not the TS literal, or vice versa) for the
sake of avoiding one trivial GET endpoint.

**Alternatives considered**: Hardcode the same 8 strings again in a new
`frontend/src/lib/event-types.ts` module (rejected: duplicates the Phase 0
§4 decision's source of truth for no benefit, and is exactly the kind of
drift-prone duplication the mock engine's *own* pre-existing
`frontend/src/lib/types.ts` list already demonstrates the risk of once two
independent copies exist).
