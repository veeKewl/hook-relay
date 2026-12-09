# Data Model — Reliable Delivery

## Application and endpoint policies

| Application field | Endpoint field | Delivery snapshot field | Type and constraints |
| --- | --- | --- | --- |
| `Application.retries_enabled` | `WebhookEndpoint.retries_enabled` | `Delivery.policy_snapshot.enabled` | Boolean. The application default is true. |
| `Application.max_attempts` | `WebhookEndpoint.max_attempts` | `Delivery.policy_snapshot.max_attempts` | Integer from 1 through 10 including the initial attempt. The application default is 5. |
| `Application.initial_delay_seconds` | `WebhookEndpoint.initial_delay_seconds` | `Delivery.policy_snapshot.initial_delay_seconds` | Integer seconds, at least 1 and at most the configured maximum delay. The application default is 30. |
| `Application.max_delay_seconds` | `WebhookEndpoint.max_delay_seconds` | `Delivery.policy_snapshot.max_delay_seconds` | Integer seconds, at least the initial delay and at most 86,400. The application default is 1,800. |

Application policy fields are required. Endpoint override fields are all null for inheritance or all present. Enforce the same value constraints in settings input and storage. A disabled policy gives new work one initial attempt. An enabled policy with a cap of one has the same budget. `Delivery.policy_snapshot` is immutable and required for Phase 6 initial fan-out, with a null snapshot allowed for Phase 5 rows. Use the existing publication app lock and one coherent endpoint read to capture policy, URL and revision in the fan-out statement. Configuration changes affect future deliveries.

`WebhookEndpoint.destination_revision` is a nonnegative integer. Advance it only when a committed update changes the configured URL, including a change that restores an earlier URL. Policy edits and signing-secret rotations leave the revision unchanged.

## Logical delivery

| Field | Rule |
| --- | --- |
| `id`, `application_id`, `event_id`, `webhook_endpoint_id`, `destination_url`, `created_at` | Preserve identity, original URL and creation time. Existing unique event/endpoint pair and same-application references remain authoritative. |
| `original_destination_revision` | Immutable nonnegative endpoint revision captured during modern fan-out. Null only for Phase 5 deliveries. Modern automatic retry compares both the original URL and this revision with the current endpoint. Manual replay checks its own confirmed revision. |
| `engine_version` | Distinguishes pre-cutover initial/recovery processing and new policy-driven work. Legacy mode never enters a Phase 6 automatic cycle. A replay of legacy history uses the new replay claim rules regardless of this field. |
| `status`, `attempts_count`, `current_attempt_id`, `last_attempt_started_at` | Extend existing persisted status with Scheduled. Count every claim monotonically, including any replay. Widen the total count and attempt-number fields as needed and replace the historical two-attempt ceiling for Phase 6 work. Keep the status, count, current attempt, and attempt row consistent at commit. |
| `work_kind`, `work_generation`, `work_due_at`, `last_enqueued_at` | Pending initial and replay use an immediate durable due time. Scheduled automatic work holds its booked due time. A new unit advances the generation and resets its reservation. No dispatchable due time remains during processing or terminal state. Generation advances only for a new work intent, never for repeated enqueue. Public next retry displays only while Scheduled. |
| `automatic_attempts_count`, `interruption_recovery_used` | Automatic-cycle budget includes the initial claim and all automatic retries, including interrupted or pre-send claimed work. Reserve the single interruption recovery when it is durably scheduled. Manual replays never consume this budget. |
| `processing_expires_at`, `recovery_eligible_at` | Derive from the claim time using the deadlines below. Recovery eligibility is null for replays and interruption-recovery attempts. Clear both on finalization. Preserve legacy attempt deadlines. |
| `failure_generation`, `last_terminal_failed_at`, `last_failure_reason` | Increment generation and set failure timestamp and bounded reason on each terminal failure, including a pre-claim cancellation. Preserve the most recent failure while its replay is queued or processing. A reason is independent of the presence of an attempt. |
| `first_terminal_failure_at` | Nullable timestamp set once when the original automatic cycle first becomes Failed. Backfill from Phase 5 terminal failure evidence. When present, the legacy projection is Failed with this update time. Modern replay can change the current outcome and latest failure fields without changing this timestamp. |
| `current_replay_item_id`, `unresolved_send_attempt_id` | Link only to rows belonging to this delivery. Current replay identifies queued/processing replay work. Unresolved send identifies the authorized attempt that may still send. Replay admission requires no unresolved owner, independently of Failed status. |

## Attempts and authoritative closure

| Fields | Type and constraints |
| --- | --- |
| `DeliveryAttempt.id`, `DeliveryAttempt.delivery_id`, `DeliveryAttempt.attempt_number` | UUID identity, required delivery reference, and positive integer sequence. Attempt number increases monotonically for a delivery. Preserve uniqueness of delivery and number and the same-delivery current-attempt reference. |
| `DeliveryAttempt.destination_url` | Required internal URL snapshot. Only the safe origin is serialized. |
| `DeliveryAttempt.origin`, `DeliveryAttempt.interruption_recovery`, `DeliveryAttempt.replay_item_id` | An attempt is `initial`, `automatic_retry`, or `manual_replay`. The boolean recovery flag applies only to automatic retries. A replay item reference is required for manual replay and must belong to the same delivery. Derive historical origin and recovery from the Phase 5 attempt sequence. |
| `DeliveryAttempt.outcome`, `DeliveryAttempt.error_category` | Outcome is null while open, then delivered or failed. The modern projection distinguishes interruptions using the recorded reason. Error category is a nullable controlled value. Final outcomes and diagnostics are immutable. |
| `DeliveryAttempt.started_at`, `DeliveryAttempt.request_started_at`, `DeliveryAttempt.completed_at`, `DeliveryAttempt.observed_at` | Required processing time, nullable actual request start, completion when finalized, and nullable observation time for a known result. Never infer missing historical evidence. |
| `DeliveryAttempt.http_status`, `DeliveryAttempt.duration_ms` | Nullable integer observed response status in the supported HTTP range and nullable nonnegative duration in milliseconds. Only actual measurements are stored. |
| `DeliveryAttempt.send_authorized_at`, `DeliveryAttempt.transport_closed_at`, `DeliveryAttempt.scheduled_retry_at` | Nullable timestamps for durable send permission, verified transport closure, and the booked retry attributed to the attempt. The booked time is retained after dispatch or cancellation. Verified closure is monotonic and can be recorded separately after finalization. |

Retain send-authorized and confirmed-transport-closed timestamps. Before a new owner can replace an interrupted worker, the delivery transaction must establish that the old attempt was fenced before authorization or that the safe client's transport closed. The original worker's trusted post-close path may record monotonic, attempt-bound closure evidence after expiry and clear that attempt's unresolved marker in one delivery-locked transaction. Verify original ownership and correlation and reject an unrelated or still-open transport. Persist a known authoritative result and closure together when available, so the expiry process cannot supersede a committed 2xx. If finalization already lost authority, the proof-only path cannot write outcome, request data, scheduling state, or attempt number. Record only proof and eligibility. Time elapsed, a late result alone, or a dead database connection never suffices. Legacy closure evidence may satisfy the same proof checks. Ambiguous history retains the unresolved marker.

## Replay item and confirmation

Use one application-owned `delivery_replay_items` row per original selected delivery. The preview may return the scoped proof. Persist only the digest and exclude the proof from logs, history and receipts.

| Fields | Type and constraints |
| --- | --- |
| `DeliveryReplayItem.id`, `DeliveryReplayItem.application_id`, `DeliveryReplayItem.workspace_id`, `DeliveryReplayItem.delivery_id` | Required UUIDs with primary identity and same-owner foreign keys. The workspace identifies the authenticated initiator. |
| `DeliveryReplayItem.confirmation_id`, `DeliveryReplayItem.confirmation_digest` | Required stable UUID grouping the fixed selection in a workspace, and a required immutable digest binding the exact confirmation. The workspace, confirmation and delivery tuple is unique. |
| `DeliveryReplayItem.expected_failure_generation`, `DeliveryReplayItem.expected_endpoint_revision` | Immutable nonnegative integers captured by preview. Acceptance requires a current terminal failure with the same generation and a matching destination revision. The accepted delivery and failure generation pair is unique. |
| `DeliveryReplayItem.destination_change_acknowledged`, `DeliveryReplayItem.destination_url` | Required acknowledgment boolean. Internal URL is captured on acceptance and null for unfinished or refused admission. |
| `DeliveryReplayItem.admission_status`, `DeliveryReplayItem.result_at`, `DeliveryReplayItem.accepted_at`, `DeliveryReplayItem.refusal_reason` | Admission uses the states below. Result time is null until the first recorded acceptance or refusal. Acceptance time is required only on acceptance, and a controlled reason is required only on refusal. Final admission fields are immutable. |
| `DeliveryReplayItem.execution_status`, `DeliveryReplayItem.execution_failure_reason` | Null before acceptance. Execution state changes according to the states below. A failed or canceled replay records a controlled reason, including when it did not create an attempt. |

| State | Meaning |
| --- | --- |
| Admission `unfinished` | Authorized fixed-selection item exists with no recorded admission result. |
| Admission `refused` | Terminal recorded refusal, with a safe reason. It spends no allowance. |
| Admission `accepted` | Immutable replay receipt with stable ID, workspace acting as initiator, accepted time, snapshots and durable dispatch intent. Its time is the rate-limit ledger. |
| Execution `queued`, `processing`, `delivered`, `failed`, `canceled` | Mutable observation of accepted work. Canceled before a claim has no attempt and carries a safe reason. An interrupted owner may settle as failed with unknown outcome. Admission remains accepted. |

Register the full fixed selection atomically after tenant validation. Use the workspace row as a short admission lock for registration and for each item's transaction. Recheck ownership of the fixed selection on resubmission. Inside item admission, lock the workspace, item, application, endpoint and delivery in that order where applicable. If the target or failure changed since preview, record a refusal. Otherwise count accepted items in `(now - 1 hour, now]` using the database clock after acquiring the workspace lock. Admit at most 100 per workspace and 5 per delivery. Persist acceptance, allowance, replay pointer and immediate due time together. Refusals or replays of a completed receipt do not change allowance. Workers never acquire the workspace admission lock. Worker transactions needing multiple owners use application, endpoint, then delivery order. A linked replay execution update happens under its delivery lock. Admission locks an unfinished item only and does not lock an already accepted row ahead of its delivery.

## Lifecycle and transaction boundaries

| Work kind | Recovery eligibility from processing start | Hard expiry from processing start |
| --- | --- | --- |
| Phase 6 initial and ordinary automatic retry | From 30 seconds until expiry, when the policy allows one safe interruption recovery | 90 seconds |
| Phase 6 interruption-recovery attempt | None | 30 seconds |
| Manual replay of any delivery | None | 30 seconds |
| Pre-cutover initial and recovery work | Phase 5 rules | Phase 5 deadlines |

| Current state | Condition | Transaction result |
| --- | --- | --- |
| Pending or due Scheduled | Expected work generation and kind match and no unresolved/active owner | Create the next attempt, consume appropriate budget, set current owner and move to Processing. If canceled before claim, persist Failed with no invented attempt. |
| Processing | Current owner records 2xx | Complete the attempt and mark Delivered. Clear dispatch. |
| Processing | Current owner records a classified retryable failure, automatic budget remains | Complete the attempt with its historical due time and commit a new Scheduled generation. |
| Processing | Permanent/exhausted/disabled outcome, blocked send, or completed failed replay | Finalize attempt and mark Failed with the safe reason. A replay never schedules automatic follow-on. |
| Processing | Automatic attempt stale, safely retired before expiry, one recovery and policy budget available | Record the interrupted attempt, book one recovery retry under the same backoff policy, and fence the earlier owner. The database-only pass performs this transition even when Redis is unavailable. |
| Processing | Deadline passes without safe proof or an interruption recovery attempt itself becomes stale | Finalize Failed with an unknown outcome per spec. Keep unresolved send ownership only while applicable. Other expired work with confirmed evidence records the known classification available to it without authorizing replacement. |
| Failed | Trusted late closure arrives for the unresolved attempt | Store evidence and clear its unresolved marker without changing failure generation, reason, first terminal time or historical outcome. |
| Failed | Eligible replay accepted for current failed generation and confirmed destination | Move to Pending using a new replay generation. Previous finalized attempts and history stay intact. |

Use database time under the transition lock for claim, expiry and due eligibility. For Phase 6 work, first evaluate hard expiry even when reconciliation has yet to reach the row. A later result cannot book an automatic retry or replace an expired outcome. If expiry occurs without an authoritative result, closure only establishes that another send cannot overlap. Report no send only with a pre-authorization fence, except that a recovery attempt that is itself interrupted retains the unknown outcome required by the spec. Automatic retries compare the original captured URL and revision with the current endpoint. Replays compare the confirmed URL and revision. At the last pre-write gate, serialize current owner and target checks with app/endpoint mutations. Hold locks for local reads, signing and state writes only. Verify closure from the pinned transport's safe close boundary before any recovery.

The sweeper reserves and releases bounded batches in database transactions. Dispatch jobs carry application ID, delivery ID and generation. Each claim verifies all three and rejects early or superseded work. Redis submissions and reservation timeouts cannot erase due work. Any Phase 5 job accepted with the historical delivery-only argument is confined to compatible legacy initial/recovery work. It may never claim a Phase 6 schedule or replay.

## Indexes and rollout

- Extend partial dispatch indexing for ready Pending and Scheduled work by due time and reservation, with ID tie-break. Add a partial expiration index for Processing. Preserve independent expiry/recovery from queue submission.
- Use existing application and delivery-creation indexes, and add an application/endpoint/creation variant when query plans justify it. Use a partial application/failure-time/ID index for terminal failures and active replays. Reuse the delivery/attempt-number index for history and add accepted-at indexes for replay counts by workspace and delivery. Review plans on the representative fixture before adding indexes.
- Expand columns and indexes safely before enabling Phase 6 writers. Backfill legacy mode, failure generation and last failure time from recorded evidence in bounded batches. Mark ambiguous interrupted rows unresolved where prior send authorization cannot be excluded. Use the old attempt checks through the first terminal result for legacy Pending/Processing. No historic failure gets a retry at rollout. Guard any reversible rollback of the old global attempt and status constraints against data those constraints cannot represent.
- Stop or drain old worker processes and pause legacy publication during cutover before enabling new writers. Verify the raw-history compatibility switch stays disabled. Validate constraints after the backfill. After new states or histories exist, roll back active UI/code only to a build that understands the expanded schema and stops new admissions safely. Retain attempt and audit data. Do not run old incompatible workers or shrink the schema while new work exists.
