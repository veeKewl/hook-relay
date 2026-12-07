# Phase 0 Research: Event Ingestion & Asynchronous Webhook Delivery

All items below resolve a "NEEDS CLARIFICATION" left open by the Technical
Context, or record a deliberate design decision the spec explicitly
delegated to this planning phase (most notably the database-to-queue
reliability mechanism). No open unknowns remain.

## §1. Synchronous fan-out vs. async fan-out job

**Decision**: Subscription matching and delivery-record creation
(spec FR-012–FR-015) run **synchronously**, inside the same database
transaction that persists the `Event` row, as part of
`Events::Publisher#call`. Only the per-endpoint outbound HTTP attempt is
backgrounded (one `DeliveryJob` enqueued per created `Delivery`, after the
transaction commits).

**Rationale**: Matching and delivery-record creation are bounded,
index-backed DB reads/writes with no external I/O — cheap enough to keep
inside the request and still meet SC-001 (<500ms). Doing it synchronously
makes "accepted events and delivery records are durably persisted before
any delivery is attempted" (FR-016) trivially, structurally true — there is
no window where an event exists without its deliveries, so there is nothing
to "fan out" later and no second outbox stage to track. It also removes the
entire class of problems an async fan-out step would otherwise need to
solve (its own idempotent retry-safety, its own race with publish
idempotency), which a straightforward reading of spec User Story 2 Scenario
4 ("delivery-record creation is attempted more than once... due to a
retried background step") anticipated might be necessary — with synchronous
fan-out, the only remaining case is a request-level retry (handled by
publish idempotency, FR-008–FR-010) or two literally concurrent requests
racing a conflicting idempotency key (handled below, §5), not a retried
background step.

**Alternatives considered**: *Asynchronous fan-out job* (enqueue a
`MatchSubscriptionsJob` after persisting the event) — rejected: it would
need its own durability guarantee (an outbox marker on `Event`, e.g.
`fanned_out_at`, plus its own sweeper coverage), doubling the amount of
"has this stage run yet" state to track for no benefit, since matching
itself never calls out to the network.

## §2. The claim algorithm (worker-execution deduplication, authoritative definition)

This is the single definition of how a `Delivery` is claimed, attempted,
and completed. §3's sweeper and data-model.md's state-transition table
both reference this section rather than restate it.

**Decision**: `DeliveryJob#perform(delivery_id)` is the *only* place a
`Delivery` is ever claimed — never the sweeper directly (the sweeper only
enqueues `DeliveryJob`; the job itself does the claim, every time it runs,
whether that run came from the original `perform_async` or from the
sweeper finding a stale row). One atomic, conditional SQL update, inside a
single DB transaction with the attempt-row bookkeeping:

```ruby
def claim(delivery_id)
  new_attempt_id = SecureRandom.uuid

  Delivery.transaction do
    claimed = Delivery
      .where(id: delivery_id)
      .where("attempts_count < 2")
      .where("status = 'pending' OR (status = 'processing' AND last_attempt_started_at < ?)", stale_before)
      .update_all(
        status: "processing",
        current_attempt_id: new_attempt_id,
        attempts_count: Arel.sql("attempts_count + 1"),
        last_attempt_started_at: Time.current,
      )
    next nil if claimed.zero? # another worker already claimed it, or it's no longer eligible

    delivery = Delivery.lock.find(delivery_id) # re-read inside the txn for the dangling-attempt check below
    if (dangling_id = delivery.attempts.where(completed_at: nil).where.not(id: new_attempt_id).pick(:id))
      # The previous attempt (claimed by this same job on an earlier run,
      # or orphaned by a worker crash) never recorded an outcome — close it
      # before starting the new one, so no attempt row is ever left open
      # (SC-009), and the attempt_number sequence stays correct even if
      # this job instance is itself the one recovering its own prior claim.
      DeliveryAttempt.where(id: dangling_id, completed_at: nil)
        .update_all(outcome: "failed", error_category: "interrupted", completed_at: Time.current)
    end

    DeliveryAttempt.create!(
      id: new_attempt_id, delivery_id: delivery_id,
      attempt_number: delivery.attempts_count, # already incremented above
      destination_url: delivery.destination_url, started_at: Time.current,
    )
    new_attempt_id
  end
end
```

If `claim` returns `nil`, the job ends immediately (no-op) — this covers
both "another worker already claimed it" and "it's already at the 2-attempt
cap and still stuck" (the latter is handled by a *separate*, equally atomic
transition, below, not by `claim`). A row stuck `processing`, stale, and
already at `attempts_count == 2` cannot match `claim`'s `WHERE
attempts_count < 2` clause at all, so it is never re-claimed; instead:

```ruby
def force_fail_if_exhausted(delivery_id)
  Delivery.transaction do
    # Lock the Delivery row FIRST, before touching delivery_attempts — the
    # same acquisition order `claim` uses (it locks Delivery via its own
    # `update_all`/`lock.find` before creating/closing an attempt row).
    # Every transaction in this section follows this identical order
    # (Delivery, then DeliveryAttempt), so two transactions can never lock
    # these same two rows in opposite orders — the textbook precondition
    # for a deadlock. With that lock held, the steps below can no longer
    # interleave with the completion path's own transaction (one or the
    # other fully runs first), so write ONE guarded Delivery `UPDATE` with
    # its full condition, and only close the attempt if that specifically
    # matched — never the reverse order: closing the attempt unconditionally
    # first would risk leaving it closed with no Delivery write to match
    # (e.g. if this delivery had already moved on by the time this
    # transaction's lock was granted), stranding nothing to ever set
    # `status: "failed"` on.
    moved_to_failed = Delivery
      .where(id: delivery_id, attempts_count: 2, status: "processing")
      .where("last_attempt_started_at < ?", stale_before)
      .update_all(status: "failed")
    next if moved_to_failed.zero? # already resolved by the completion path, or no longer actually stale/exhausted

    Delivery.find(delivery_id).attempts
      .where(completed_at: nil)
      .update_all(outcome: "failed", error_category: "interrupted", completed_at: Time.current)
  end
end
```

Every write that records a *real* (non-interrupted) outcome follows the
identical shape — lock the Delivery row first (implicitly, via the guarded
`UPDATE`'s own row lock), close the attempt only once that guarded write
has actually matched, all in one transaction — so the two code paths can
never race each other into reversing a terminal status,
and never deadlock against each other either:

```ruby
Delivery.transaction do
  Delivery.where(id: delivery_id).lock.pick(:id) # same lock-order rule as above

  attempt_closed = DeliveryAttempt.where(id: attempt_id, completed_at: nil)
    .update_all(outcome:, http_status:, duration_ms:, completed_at: Time.current, error_category:)
  next if attempt_closed.zero? # someone else (force_fail_if_exhausted) already closed this attempt

  Delivery.where(id: delivery_id, current_attempt_id: attempt_id, status: "processing")
          .update_all(status: outcome)
end
```

**Why the extra `status: "processing"` guard and the gate on
`attempt_closed`**: without them, a worker that stalls (a GC pause, a
suspended VM) long enough for the sweeper to force-fail its delivery, then
resumes and finishes normally, could flip an already-terminal `"failed"`
delivery back to `"delivered"` — reversing a terminal status, which FR-033
forbids outright. With them: whichever of the two code paths' attempt-row
`UPDATE ... WHERE completed_at IS NULL` runs *first* wins — it is the only
one that can affect a row, because the loser's `completed_at` is no longer
`NULL` by the time it runs — and only the winner's subsequent Delivery
write is attempted at all (`next if ... zero?`), so a resumed, late-finishing
attempt whose row was already closed by `force_fail_if_exhausted`
genuinely does nothing further.

**Why no `current_attempt_id` foreign key**: `claim` must set
`current_attempt_id` to a new id in the same statement that transitions
`status`, before that `DeliveryAttempt` row exists (the id is generated
client-side with `SecureRandom.uuid` specifically so this ordering is
possible) — a `NOT NULL`/`FOREIGN KEY` constraint on `current_attempt_id`
would make that single `update_all` fail. `current_attempt_id` is an
unconstrained UUID column, validated only at the application layer; a
unique index on `delivery_attempts (delivery_id, attempt_number)` is the
DB-level integrity guarantee instead (two attempts for the same delivery
can never share a number, which is what actually matters).

**Rationale (the "zombie worker" guard)**: if attempt 1's HTTP call is
merely slow — not crashed — and the sweeper later causes a second
`DeliveryJob` run that claims attempt 2, attempt 1's eventual completion
write is scoped to `attempt_id: 1`; `current_attempt_id` has already moved
to attempt 2, so attempt 1's late write updates only its own, now-stale
`DeliveryAttempt` row (via the `completed_at: nil` guard — it can only
write once) and never overwrites the `Delivery`'s current status (FR-019,
SC-004, SC-009). No row-level lock is held for the HTTP call's duration, so
one slow destination cannot block other workers or the sweeper.

**Alternatives considered**: `SELECT ... FOR UPDATE` row locking around the
whole attempt — rejected: holding a Postgres row lock across a 10-second
outbound HTTP call starves any other code path needing that row. An
optimistic-locking gem (`lock_version`) — rejected: the conditional
`update_all` above already gives the same compare-and-swap guarantee with
one indexed query and no extra gem (Principle X). Creating the
`DeliveryAttempt` row before attempting the claim — rejected: this is
exactly the bug this revision fixes (an orphaned open attempt on every
failed claim); the attempt row is only ever created *inside* the same
transaction that successfully claims the delivery.

## §3. Database-to-queue durability: the sweeper, not an outbox table

**Decision**: The `deliveries` table **is** the outbox — a `pending` row
*is* undispatched work; a `processing` row past its staleness threshold
*is* interrupted work. A single in-process sweeper thread, started once
per Sidekiq server process via `Sidekiq.configure_server { |c| c.on(:startup) { Deliveries::Sweeper.start! } }`
and stopped via `c.on(:shutdown) { Deliveries::Sweeper.stop! }`, polls
Postgres directly on a fixed interval (every 15s), with each tick wrapped
in `Rails.application.executor.wrap { ... }` (so framework state — like
Active Record's connection handling — stays consistent exactly as it would
inside a request or a Sidekiq-managed job). **The sweeper never claims or
completes anything itself** — it only decides what needs a `DeliveryJob`
run and enqueues one; `claim`/`force_fail_if_exhausted` (§2) are the only
code that touches `status`:

1. `status = 'pending'` rows older than a short grace period (10s — covers
   the case where the initial `DeliveryJob.perform_async` call itself
   failed to reach Redis) — `DeliveryJob.perform_async(delivery.id)`.
2. `status = 'processing'` rows whose `last_attempt_started_at` is older
   than the staleness threshold (30s — see §8) and `attempts_count < 2` —
   `DeliveryJob.perform_async(delivery.id)` again; that job run's own
   `claim` call is what actually performs the recovery attempt and closes
   the dangling prior attempt (§2).
3. `status = 'processing'` rows stale and already `attempts_count == 2` —
   call `force_fail_if_exhausted(delivery.id)` directly (no job needed; no
   HTTP attempt is going to happen), which marks the delivery `failed` and
   closes its dangling attempt (§2).

Steps 1 and 2 are harmless to run more than once for the same delivery
(`claim`'s own CAS no-ops a redundant enqueue), but under a growing queue
backlog, every 15s tick re-enqueueing every still-eligible row (and every
Sidekiq process running its own sweeper) would otherwise pile up redundant
`DeliveryJob` entries in the queue. `deliveries` therefore also has a
`last_enqueued_at` column, and the sweeper's own enqueue step is itself a
small CAS: `Delivery.where(id: delivery_id).where("last_enqueued_at IS NULL OR last_enqueued_at < ?", 60.seconds.ago).update_all(last_enqueued_at: Time.current)`,
enqueuing only if that update affected a row. This bounds redundant
enqueues to at most once a minute per delivery regardless of poll
frequency or sweeper-process count, without affecting correctness (it is
purely a queue-growth optimization — `claim`'s CAS remains the sole
correctness guarantee even if this dedup step were removed).

`DeliveryJob` itself sets `sidekiq_options retry: 0`: Sidekiq's own
automatic re-execution is explicitly **not** the recovery mechanism (spec
US3-S7 requires exactly this — a re-execution that finds a delivery still
legitimately `processing` must do nothing, which `claim`'s `WHERE` clause
already guarantees regardless of *why* the job is running again). A raised
exception inside the job still routes to Sidekiq's dead set once
(`retry: 0` sends a failed job there instead of silently dropping it),
giving Principle VIII visibility, while the sweeper's `processing`-
staleness detection is the only thing that ever triggers a second attempt.

**Why this survives a Redis outage**: the sweeper thread's own loop depends
only on a live Postgres connection to find work; if `DeliveryJob.perform_async`
raises because Redis is unreachable, the loop logs it and tries again next
tick — the row stays `pending`/`processing` and eligible, so recovery
resumes automatically the moment Redis comes back, with no separate
"restart the chain" step and no single point of failure in a self-
rescheduling job chain. The Sidekiq server's Active Record connection pool
must be sized to at least `concurrency + 1` so the sweeper thread always
has a connection available alongside every worker thread. This needs two
separate values, not one: Sidekiq itself defaults its own `concurrency` to
`ENV["RAILS_MAX_THREADS"]` when no explicit `-c` flag is given (confirmed
in the installed `sidekiq` gem's `lib/sidekiq/cli.rb`) — the *same*
variable `database.yml` reads for `pool` — so simply raising
`RAILS_MAX_THREADS` on the `sidekiq` service would raise concurrency and
pool size together and the sweeper would still have no spare connection
under full worker load. The `sidekiq` compose service's command is
therefore given an explicit `-c` flag (e.g. `bundle exec sidekiq -c 5`,
decoupling concurrency from the environment variable), and that same
service's own `RAILS_MAX_THREADS` is set to `6` (concurrency + 1) so its
connection pool — and only its pool — has the spare connection the
sweeper thread needs. The Puma/`backend` service's own `RAILS_MAX_THREADS`
is untouched (it has no sweeper thread and is a separate pool).

**Alternatives considered**: *A self-rescheduling Sidekiq job*
(`SweeperJob#perform` does its sweep, then calls
`SweeperJob.perform_in(15.seconds)` on itself) — rejected: if Redis is down
at the moment it would reschedule itself, the chain dies outright and
nothing restarts it; multiple Sidekiq processes booting also risks several
independent chains. *`sidekiq-cron`* — rejected: a real, maintained gem,
but it is still a new dependency for a problem a single `Thread.new { loop { ... } }`
inside the process Sidekiq already runs solves with zero new code paths
to operate (Principle X, AGENTS.md dependency-management guidance). *A
literal separate outbox table, drained by a publisher process* — rejected:
`deliveries` already has every field (`status`, `last_attempt_started_at`)
a dedicated outbox row would need; a second table recording "this delivery
needs dispatching" would just duplicate the first. *The sweeper claiming
rows itself, directly* — rejected (this revision's fix): it would duplicate
`claim`'s transaction logic in a second place, and nothing would then stop
a duplicate `DeliveryJob.perform_async` (from a retried enqueue, or Sidekiq
Web UI's "retry now") from racing the sweeper's own claim; routing every
claim through the same `DeliveryJob#perform` call, regardless of who
enqueued it, is what makes "at most one claimant at a time" a single,
reviewable code path.

## §4. Signing-secret storage (resolves spec Clarification Q2)

**Decision**: `WebhookEndpoint` gains `encrypts :signing_secret_ciphertext`
(Rails 8's built-in Active Record Encryption, non-deterministic — it is
never queried by value, only decrypted at send time). No new gem; keys are
generated once via `bin/rails db:encryption:init` and stored in
`config/credentials.yml.enc` under `active_record_encryption:` (primary
key, deterministic key, key-derivation salt), exactly like any other Rails
credential. Both `WebhookEndpoint#generate_signing_secret` (creation) and
`#rotate_secret!` populate this field with the same freshly generated
plaintext secret they already reveal once in the API response (FR-031);
the existing bcrypt digest/prefix fields are untouched and keep serving
their existing "masked indicator" display purpose.

**Rationale**: this is the smallest possible, most idiomatic amendment —
no new gem, no manual IV/nonce column management (Active Record Encryption
handles that internally), and it cleanly separates "a value used only to
prove a secret was presented" (the existing bcrypt digest) from "a value
HookRelay itself must be able to read back" (the new encrypted field),
which is exactly the distinction Clarification Q2 draws.

**Key management per environment**: **development** uses its own
`bin/rails db:encryption:init` output, stored in `backend/config/credentials.yml.enc`
/ `backend/config/master.key` — confirmed `.gitignore`d
(`git check-ignore -v backend/config/master.key` matches `/config/*.key`),
so each developer/environment generates its own, never shared or
committed. **Test and CI** do *not* use a credentials file at all (CI has
no `master.key` to decrypt one with) — a fixed, literal key triplet is set
directly in `backend/config/environments/test.rb`:

```ruby
config.active_record.encryption.primary_key = "test" * 8
config.active_record.encryption.deterministic_key = "test" * 8
config.active_record.encryption.key_derivation_salt = "test" * 8
```

(32-byte-minimum values; literal, non-secret, checked in — this is
explicitly the pattern Rails' own guide recommends for the test
environment, since these keys protect nothing in a test database).
**Production** keys come from the deployment environment's own secret
store (e.g. `RAILS_MASTER_KEY` env var, however the project already
deploys `backend/config/master.key`-equivalent secrets — out of scope for
this phase to change) — generated once via `db:encryption:init` against
the production credentials file and never committed.

**Alternatives considered**: `attr_encrypted` / `lockbox` gems — rejected:
Rails 8 ships this natively; adding either would be a dependency for
something the framework already does (AGENTS.md dependency guidance).
Requiring every Phase-4-era endpoint to be re-created — rejected without
even being offered as a real option (per the resolved Clarification): it
would destroy existing endpoint identifiers, subscriptions, and
configuration for no reason when "treat as needing rotation until the
owner rotates it" preserves everything and is one `rotate_secret!` call.

## §5. Idempotency-key conflict handling and concurrent publish races

**Decision**: `events` has a partial unique index on
`(application_id, idempotency_key) WHERE idempotency_key IS NOT NULL`.
`Events::Publisher#call` attempts the `Event` insert inside its own
`ActiveRecord::Base.transaction(requires_new: true)` savepoint — nested
inside the outer publish transaction from §1, not sharing its failure
state — specifically so that a `RecordNotUnique` here rolls back only this
inner savepoint, leaving the outer transaction (and, in a test suite using
transactional fixtures, the test's own wrapping transaction) perfectly
usable afterward. If the insert raises `ActiveRecord::RecordNotUnique`, the
rescue re-reads the conflicting row
(`Event.find_by!(application: application, idempotency_key: key)`) and
compares `event_type` and `payload` (a direct Postgres `jsonb` equality
comparison) against the just-attempted values:

- Match on both → treat as a safe replay: return the existing event, `202`
  (no new delivery records, no new dispatch — FR-009).
- Mismatch on either → `409 Conflict` (FR-010).

This same compare-on-conflict path is what two genuinely concurrent
requests with the same key race into (one wins the `INSERT`, the other
catches `RecordNotUnique`), so no separate advisory lock is needed to
satisfy "concurrent event submission" test coverage (FR-057).

**Status codes**: `202 Accepted` for a newly created event (dispatch is
asynchronous and not yet complete) and for a matched replay (same
reasoning: the original dispatch may still be in flight); `409 Conflict`
for a key/payload mismatch; `422 Unprocessable Content` for validation
failures (event type, payload shape — not size, which is 413, §11),
matching the existing error
envelope's convention (`render_validation_errors`). The idempotency key is
read from an `Idempotency-Key` request header (not a body field), matching
the header-based convention this exact mechanism uses industry-wide and
keeping the JSON body exactly as the spec's example shows it (`type`,
`data`).

**Alternatives considered**: A `SELECT ... FOR UPDATE` / advisory lock
before insert to prevent the race entirely — rejected: more complex than
"let the unique index raise, then resolve," with no behavioral difference
to the client.

## §6. Application API key: format, storage, and lookup

**Decision**: A key's plaintext shape is `hr_live_<lookup_id><secret>`
(`hr_live_` prefix matching the existing Documentation page's example;
`lookup_id` a 12-character random base36 string; `secret` 32 bytes of
`SecureRandom.hex`). `ApplicationApiKey` stores: `lookup_id` (indexed,
unique), a random per-row `key_salt`, and `key_digest = SHA256(key_salt + secret)`
(hex). Verification: parse the token, look up the row by `lookup_id`
(single indexed-equality query — O(1), not a scan), reject if `revoked_at`
is present, then compute `SHA256(row.key_salt + secret)` and compare to
`row.key_digest` with `ActiveSupport::SecurityUtils.secure_compare`
(constant-time).

**Rationale — why not bcrypt, and why this still satisfies Constitution
VI's "salted hash" requirement**: `WebhookEndpoint`'s existing bcrypt digest
is only ever compared against *one specific, already-known* endpoint
(looked up by its own id first), so bcrypt's deliberate slowness costs
nothing. An API key, by contrast, must be looked up *by the token itself*
on every single publish request with no other identifier available —
without an indexed lookup key, verifying it would mean iterating every
active key and bcrypt-comparing each one, which does not scale and would
make publish latency depend on how many keys exist (risking SC-001). The
`lookup_id` segment solves exactly this the same way GitHub and Stripe's
own token formats do: it is not secret (knowing it alone grants nothing),
it exists purely so the row can be found in O(1), and the actual secret
material is still hashed with a random, per-row salt before being stored —
genuinely "a salted hash, never plaintext or reversibly encrypted," just
using a fast digest (SHA-256) instead of a deliberately slow one, which is
the correct, standard trade-off for a high-entropy machine credential
rather than a human-chosen password.

**Alternatives considered**: Plain `SHA256(secret)` with no per-row salt,
looked up by the full digest — rejected: a leaked read-replica or backup
would let every key be identified by its digest alone across any dataset
that also leaked (rainbow-table/precomputation risk), which a random
per-row salt defeats; this was the actual, important content of
Constitution VI's "salted hash" requirement and would not have genuinely
satisfied it. Plain bcrypt with no lookup id (scan-and-compare) — rejected,
performance per the rationale above.

## §7. SSRF-safe outbound delivery: TOCTOU, DNS rebinding, and client choice

**Decision**: A shared `Deliveries::SafeRequestClient` performs every
outbound delivery:

1. Parse the destination URL; reject any scheme other than `https` (or,
   solely for the one allow-listed development receiver host, `http` —
   §10 / spec FR-044).
2. Resolve the hostname via a `Resolv::Hosts.new` + `Resolv::DNS.new`
   resolver chain (`Resolv.new([Resolv::Hosts.new, Resolv::DNS.new.tap { |d| d.timeouts = 2 }])`) —
   **not** `Resolv::DNS` alone, which was confirmed to return `[]` for
   `"localhost"` (it never consults `/etc/hosts`); that would make the
   development-only allow-list host (§10) unresolvable whenever the
   backend runs outside Docker and reaches the receiver via
   `localhost:4567`. The resolution timeout is bounded (folded into the
   overall connect-timeout budget, §8) so a slow/hanging resolver cannot
   itself make a delivery "stuck" past the sweeper's staleness threshold.
   Reject the destination if every resolved address is unsafe; otherwise
   pick the first safe one.
3. "Unsafe" is an explicit CIDR/range denylist (not ad hoc `IPAddr`
   predicate calls spread around), covering, after normalizing an
   IPv4-mapped IPv6 address to its IPv4 form: `0.0.0.0/8`, `127.0.0.0/8`,
   `::1/128`, `10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`,
   `100.64.0.0/10` (carrier-grade NAT), `169.254.0.0/16` and `fe80::/10`
   (link-local), `169.254.169.254/32` (the cloud-metadata address
   specifically, redundant with link-local but named explicitly per
   FR-045), `224.0.0.0/4` and `ff00::/8` (multicast), and the IETF
   "reserved"/"special-purpose" ranges (`192.0.2.0/24`, `198.51.100.0/24`,
   `203.0.113.0/24`, `240.0.0.0/4`, `fc00::/7`). This list is the one
   extracted into `DestinationSafety` (plan.md Complexity Tracking) and
   used by both this client and the registration-time validator.
4. Connect directly to that validated IP — not the hostname a second time
   — using `Net::HTTP#ipaddr=` (available since Ruby 2.6, confirmed
   present in this project's Ruby 3.4.13) to pin the TCP connection target
   while still sending the original hostname as the `Host` header and as
   the TLS SNI/certificate-verification name (`OpenSSL::SSL::SSLSocket#hostname=`
   / `Net::HTTP#verify_hostname=` equivalent). This closes the
   time-of-check/time-of-use gap (FR-046): the IP that was just validated
   is the IP actually connected to, not whatever a second, independent DNS
   lookup might return a moment later (DNS rebinding).
5. Enforce a 5-second connect timeout and a 10-second total-request
   timeout (`FR-024`); disable redirect-following entirely
   (Faraday/`Net::HTTP` do not follow redirects by default — no extra code
   needed, just no redirect-following middleware is added); stream the
   response body and stop reading once a 4KB cap is reached, rather than
   reading the full body and truncating afterward (bounds memory use
   regardless of how large a misbehaving destination's response is).

**Faraday vs. Net::HTTP**: Faraday's bundled `net_http` adapter does not
expose a way to pin the connection to a pre-resolved IP while separately
controlling the Host header and TLS SNI name — that capability exists only
on `Net::HTTP` itself (`#ipaddr=`). `Deliveries::SafeRequestClient`
therefore uses `Net::HTTP` directly for the connection/IP-pinning/TLS
concerns, recorded here as a deliberate, narrow deviation from the "existing
HTTP client conventions, preferably Faraday" guidance — Faraday remains the
project's convention everywhere else outbound HTTP is needed; this one
client needs a capability only the lower-level library exposes.

**Alternatives considered**: Resolve once and just build the request
against the hostname again (trusting the OS/resolver cache to return the
same address) — rejected outright: this is precisely the DNS-rebinding gap
FR-046 exists to close, not a reasonable alternative. A dedicated SSRF-
filtering Faraday middleware gem — rejected (plan.md Complexity Tracking):
none found combines CIDR denylisting with this specific pin-to-resolved-IP
capability as a maintained dependency.

## §8. Staleness threshold, and why the outbound call needs a monotonic deadline (not per-operation timeouts)

**The bug this section exists to close**: `Net::HTTP`'s `open_timeout` /
`read_timeout` / `write_timeout` each bound a single socket operation, not
the request as a whole — a destination that sends one byte every 9 seconds
keeps resetting `read_timeout` indefinitely and never triggers it, so an
attempt against such a destination could run far longer than any "total
request timeout" implies, outliving the staleness threshold while still
genuinely in flight. The fencing token (§2) still protects the *database*
records in that case (a late completion write cannot corrupt a newer
attempt's outcome), but it does nothing to stop HookRelay from holding an
open connection to a slow-loris-style destination indefinitely, nor from
the *destination* receiving a second, overlapping attempt while the first
is still connected.

**Decision**: `Deliveries::SafeRequestClient` computes a single monotonic
deadline (`Process.clock_gettime(Process::CLOCK_MONOTONIC) + 10` at the
start of the attempt) and derives every subsequent timeout from the
*remaining* budget, not a fresh fixed value: the connect phase (DNS
resolution + TCP connect + TLS handshake) gets whatever remains of a 5s
sub-budget; the body-read loop (`Net::HTTP#request` with a streaming block,
per §7) checks elapsed time against the deadline on every chunk and aborts
the connection the instant the deadline passes, regardless of how recently
a byte arrived — this is what actually bounds total attempt duration to
10 seconds, not `read_timeout` alone. DNS resolution itself is bounded via
the resolver chain's own 2-second DNS timeout (§7; part of the 5s connect
sub-budget, not on top of it) so a hanging resolver cannot silently consume
the whole deadline before a single connection attempt even begins.

**Staleness threshold** = 30 seconds — now genuinely an upper bound, since
the deadline above guarantees no attempt can run past 10s: 30s leaves a
wide, deliberate margin (3× the guaranteed maximum) for process/scheduling
jitter between "the deadline fired" and "the completion write actually
lands," so a delivery is only ever recovered once it is *certain* no
legitimately in-flight attempt could still finish — never while one could.
**Sweeper poll interval** = 15 seconds (half the staleness threshold, so a
stale delivery is typically caught within one extra half-interval of
crossing the threshold). **Attempt cap** = 2 (the original attempt plus
exactly one sweeper-triggered recovery attempt, per spec FR-021); the
`attempts_count` integer column on `deliveries` is incremented by the same
atomic claim query in §2, which is also what enforces the cap (`WHERE
attempts_count < 2`).

## §9. Never logging secrets

**What the existing filter already covers**: `filter_parameter_logging.rb`
already partial-matches `:secret`, `:_key`, `:salt`, and `:token` — this
already filters `signing_secret`, `signing_secret_ciphertext`, and
`key_salt` (contains `secret`/`salt`) wherever they'd appear as a logged
request parameter, and, as a side effect, `idempotency_key` too (it ends in
`_key`). That side effect is harmless (losing the idempotency key from a
dev-log "Parameters:" line costs nothing real) and is left as-is rather
than special-cased out, to avoid weakening the filter's broad-match
behavior for one field's debugging convenience.

**Decision**: `config/initializers/filter_parameter_logging.rb` additionally
adds `:key_digest` (an `ApplicationApiKey`'s hash — not already matched by
any existing pattern) to the list. This is, however, only a defense-in-depth
backstop for Rails' own automatic request-parameter log lines (`Started
POST ... Parameters: {...}`) — it does **not** cover a hand-written
`Rails.logger.info` call, which is the mechanism FR-056's structured
delivery logs actually use. Every such log line this feature emits is built
from an explicit allow-list of fields (application id, endpoint id, event
id, delivery id, attempt number, outcome, error category, response status)
assembled as a plain hash — never from an unfiltered `inspect`/`to_s` of a
model instance or a Sidekiq job's raw args dump, either of which could leak
a secret field regardless of what `filter_parameter_logging` is configured
to catch.

## §10. The local test receiver (User Story 8)

**Decision**: `dev-webhook-receiver/` is a standalone, minimal Ruby script
with exactly **one** dependency — the `webrick` gem (confirmed removed
from Ruby's standard library as of Ruby 3.0; `ruby -e 'require "webrick"'`
fails without it on this project's Ruby 3.4.13, so it must be in the
receiver's own tiny `Gemfile`, installed in its own `Dockerfile` — it is
not added to the backend's `Gemfile`, since the backend never runs this
code). Everything else (`openssl`, `json`, `socket`) is stdlib. It runs as
its own Docker Compose service under a `dev` profile (`docker compose
--profile dev up dev-webhook-receiver`) with its port published to the
host (`ports: ["4567:4567"]`, so it is reachable both as
`dev-webhook-receiver:4567` from inside the compose network — including
from a Rails backend also running via `docker compose up` — and as
`localhost:4567` from a backend run locally outside Docker, matching
however the developer is already running the rest of the stack) — never
started by a plain `docker compose up`, never referenced by a production
Dockerfile or image.

It never reads HookRelay's database or any internal credential; it learns
a signing secret the same way a genuine external integrator would —
**handed to it after the fact**, not baked in at container start (an env
var set at `docker compose up` time can't be changed without recreating
the container, which doesn't fit a workflow where a fresh endpoint/secret
is created by each Playwright run). It exposes:
- `POST /` — the actual delivery receiver: captures headers/body, verifies
  the signature (using the exact canonical-string implementation in
  `contracts/webhook-delivery-contract.md`, which the Documentation page's
  reference example also uses) against whichever secret was most recently
  set via `/_control/secret`, and answers with whatever status was most
  recently set via `/_control/respond_with`.
- `POST /_control/secret` — sets the signing secret to verify against
  (`{"secret": "whsec_..."}`) — this is what a developer (or the
  Playwright spec, programmatically, right after creating the endpoint)
  calls with the just-revealed plaintext secret; no container restart
  needed.
- `POST /_control/respond_with` — sets the next response status among
  200/400/500/503.
- `GET /_control/last` — returns the most recently captured request
  (headers, body, and whether its signature verified), for the Playwright
  e2e spec and manual use.

All state (current secret, configured response, last-captured request) is
an in-memory variable — no persistence, reset on container restart.

**Why delivery-time safety is narrowed to this one host, not a blanket
bypass**: FR-044's allow-list (`DEV_WEBHOOK_RECEIVER_HOSTS`, an
environment variable read only when `Rails.env.development?`) names this
receiver's address and nothing else — `dev-webhook-receiver:4567` (reachable
when the Rails backend itself also runs inside the compose network) and
`localhost:4567` (reachable when the backend runs locally, since the
receiver's port is published to the host, research.md §10's Decision) are
both just this one same receiver process, listed as two host:port entries
covering its two possible vantage points — never a wildcard or a range. It
is checked inside `Deliveries::SafeRequestClient` itself (not a separate
code path). Because it is its own container with no route into the Rails
app, Postgres, or Redis, naming its host changes nothing about what else
becomes reachable — unlike
an earlier design considered where the receiver lived *inside* the Rails
app itself (e.g. `backend:3001/dev/webhook-receiver`), which would have
made the allow-list entry "the Rails API's own host," and so would have
made every other internal route reachable by the same exception (rejected
for exactly this reason — it does not narrowly name one receiver, it names
the whole internal API).

**Playwright and "mock outbound HTTP in tests"**: `e2e/event-delivery.spec.ts`
publishes a real event through the running dashboard, and Sidekiq — also
running in the compose stack — really delivers it to this real receiver
container; this is the one deliberate exception recorded in plan.md's
Technical Context, directly mirroring how `e2e/webhook-endpoints.spec.ts`
already runs against the real Rails backend rather than the mock engine.
The constitution's "never make real outbound HTTP requests in tests"
governs the backend's own RSpec/WebMock suite; it does not forbid this
full-stack, docker-network-internal check, which is the entire reason User
Story 8 exists.

## §11. Publish request payload size limit

**Decision**: 256 KB maximum total request body size for
`POST /api/v1/events`, enforced **before** JSON parsing: a `before_action`
on `EventIngestionController` checks `request.content_length` and rejects
immediately (no body read at all) if it exceeds the limit or is absent for
a request claiming a body; as a backstop for a chunked/streamed request
with no `Content-Length`, the controller reads the raw body through a
size-capped `IO` wrapper (`request.body` wrapped so reading stops and
raises past 256 KB) rather than calling `request.body.read` unbounded.
Rejected with **413 Payload Too Large** (not 422) — this is specifically a
transport-level "the request itself is too big to even consider" condition,
distinct from FR-006's 422 "the body parsed fine but isn't a JSON object" —
keeping the two distinguishable lets a client tell "shrink your payload"
apart from "fix your JSON shape."

**Alternatives considered**: Parsing the full JSON body first and checking
`payload.to_json.bytesize` afterward — rejected: this is exactly the
"enforce it before JSON parsing" requirement's point — a client could
otherwise force the server to fully parse an arbitrarily large body before
rejecting it, which is wasted work and a (mild) resource-exhaustion vector
the up-front `Content-Length`/capped-read check avoids entirely.
