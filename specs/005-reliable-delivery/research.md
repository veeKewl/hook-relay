# Phase 0 Research — Reliable Delivery

## Durable scheduling and worker ownership

**Decision** — Extend the delivery row as the dispatch authority. Commit the attempt outcome, its booked retry due time, and the delivery transition together. Use a work generation to distinguish older queue notifications from newly scheduled work. Keep bounded skip-locked sweeps and time-limited enqueue reservations, with Redis calls outside the transaction and an independent database-only recovery pass.

**Rationale** — Phase 5 already commits delivery records with event acceptance and sweeps after commit. A worker restart or ambiguous queue acknowledgment cannot remove the durable intent. Redis duplicate messages are harmless when each claim checks the generation and due time under the delivery lock. [PostgreSQL 17 locking clauses](https://www.postgresql.org/docs/17/sql-select.html#SQL-FOR-UPDATE-SHARE)

**Alternatives considered** — Sidekiq scheduled retries alone put required state in Redis. A second outbox for the same delivery duplicates the established handoff. A lock held through HTTP makes a database outage an unsafe source of send authority.

## Stale processing and proof of closure

**Decision** — Retain the committed authorization fence, authoritative attempt check, and independent expiry. When safe before the recovery deadline, retire the old attempt and schedule at most one interruption recovery within the policy budget. Add monotonic, attempt-bound proof of closure separate from the finalized result so trusted late closure can reopen eligibility for a new manual confirmation.

**Rationale** — The current closure writer uses `update_current` and therefore stops accepting closure evidence once an attempt is terminal. A narrowly scoped proof update allows confirmed recovery without rewriting history or inferring that an expired worker stopped. Use the safe transport's confirmed close event. A late status, timeout, Redis acknowledgment, or lost database session is insufficient evidence on its own. Never promote ambiguous Phase 5 history to safe based on age.

**Alternatives considered** — Expired leases and queue heartbeats cannot prove that an authorized transport closed. Permanently denying replay after verified closure would leave recoverable delivery failures without the operator action selected in clarification.

## Retry classification and transport metadata

**Decision** — Keep the protected Net::HTTP adapter and signer. Extend its result with typed safe failure information and response observation time, and parse a single Retry-After only for 429/503 into a bounded wait. Draw jitter once per committed retry. Distinguish successful DNS resolution containing only prohibited addresses from authoritative negative DNS results and explicitly observed transient resolver failures. If an adapter cannot establish a transient cause, classify it as terminal. Preserve safe status/duration and ignore raw receiver content.

**Rationale** — The current empty resolution and unsafe-IP paths can collapse into the same category. Explicit resolver outcomes preserve the required distinction without widening safe destination checks. Enable observable resolver timeouts with the existing nameserver configuration, and classify a known transient transport cause such as refusal, reset or timeout separately from unknown exceptions. Preserve five-second connect and ten-second total deadlines, the separate DNS deadline, peer and TLS verification, and the disabled proxy, redirects, and nested HTTP retries. Accept HTTP-date forms and nonnegative whole seconds on receipt. Saturate long numeric values at the configured cap and drop invalid or repeated headers without storing the raw value. [Ruby resolver timeout option](https://docs.ruby-lang.org/en/3.4/Resolv/DNS.html), [RFC 9110 Retry-After](https://www.rfc-editor.org/rfc/rfc9110.html#section-10.2.3)

**Alternatives considered** — A new HTTP adapter would require revalidating Phase 5 guarantees. Blind retries by exception superclass cannot distinguish terminal TLS, safety, permanent DNS, or malformed responses.

## Policy, destination and secret consistency

**Decision** — Store a complete app default, a nullable endpoint override, and a per-delivery snapshot at fan-out. Automatic retry compares against the original URL and revision captured at publication. Replay binds the accepted confirmation to the failure generation and the destination revision confirmed by the operator. Both reject a URL edited and then restored. Recheck eligibility against app and endpoint mutations before transport and at the final send gate. Read the active secret and sign in a short endpoint-serialized operation. Release database locks before outbound work.

**Rationale** — Event fan-out already captures the original URL. The policy snapshot stabilizes retry decisions even if settings change. A destination revision detects same-origin changes and edits followed by reversion when confirmation must stay tied to a particular target. Rotation after a completed signature does not retroactively replace it. Rotation committed before signing is observed.

**Alternatives considered** — Live policies move existing budgets or change retry semantics. Origin-only confirmation misses changes to the request path or query. Binding confirmation to general endpoint timestamps would invalidate it on unrelated edits.

## Replay receipts and limits

**Decision** — Register one durable replay item per selected delivery with a shared workspace-scoped confirmation ID, keeping each item application-owned. Bind initial confirmation to an ordered-independent canonical selection, current failure generations and URL revisions, with changed-target acknowledgments. Use a workspace row lock for atomic rolling quotas across applications. Commit each accepted item's allowance and dispatch intent in the same transaction. Resubmission returns finalized admission results and resumes unfinished items.

**Rationale** — One item model serves single and bulk replay. Fixed selection prevents filter changes or interleaved operator actions from expanding the send set. A durable allowance ledger counts only first acceptance. Per-item commits keep an interrupted batch recoverable without holding a database lock across the entire admission operation.

**Alternatives considered** — In-memory or Redis-only deduplication loses receipts across restarts. A workspace-owned batch header would introduce a multi-application record solely for grouping. A new confirmation for unfinished work would contradict the selected clarification.

## Versioned reads and bounded measurement

**Decision** — Add v3 delivery summaries, separately paginated attempts, fixed-contract replay operations, and monitoring. Add effective lifecycle fields only to authorized v1 event reads. Project Scheduled to Processing and preserve the first terminal automatic-cycle result in all legacy status fields, repeated publish responses, and v2 status filters. Exclude manual replay history and replay updates from v2 legacy views. Use indexed keyset queries for failures and attempts, and PostgreSQL cohort aggregates that count logical deliveries separately from attempts.

**Rationale** — The existing v2 delivery shape includes full attempt arrays and a strict four-state contract. V3 permits compact lists and unbounded historical growth with bounded reads. Aggregate over authorized UTC creation cohorts in a single read snapshot, with a separate measured-attempt sum and count. Benchmark a second distribution with deep replay history. Adopt transactionally maintained per-delivery sums and counts only if indexed queries miss the documented target. The existing failed and overview pages can replace mocks while reusing chart, table, publishing, and detail components.

**Alternatives considered** — Adding a fifth value to the old enum would break strict consumers. Fetching history into the browser to compute metrics would mix attempts with delivery counts and grow with history. A metrics warehouse or materialized rollup is unnecessary for the bounded cohort and would add freshness and operations work.
