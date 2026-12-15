# Release procedure for retention and publish receipts

Phase 7 deploys additively with `HOOKRELAY_PUBLISH_RECEIPTS_MODE=dual_write` and cleanup disabled. Before enabling retention, take a verified backup, apply normal migrations, deploy a dual-writing API, then run with an approved maintenance account:

```sh
prod run --rm --no-deps migrate bin/rails publish_receipts:backfill
prod run --rm --no-deps migrate bin/rails publish_receipts:verify
```

Use the scoped `prod` function from the [operations guide](README.md). Record parity through the deploy window. Set `HOOKRELAY_PUBLISH_RECEIPTS_MODE=receipt` and recreate API and worker from the reviewed candidate. Exercise equivalent and conflicting submissions before the 90-day cutoff and fresh reuse after it. An expired event’s protected delivery may remain intact. Confirm rollout and rollback compatibility before setting `HOOKRELAY_RETENTION_ENABLED=1`. With cleanup off, the worker still dispatches overdue delivery work.

The separate `publish_receipts:retire_legacy_index` migration is available only in receipt mode with `HOOKRELAY_RETIRE_LEGACY_PUBLISH_INDEX=1`. Use it after all active publishers and eligible rollback releases have switched to the receipt path. Rehearse on a populated clone before applying it. If the old schema or data is unsuitable for an approved previous release, keep ingress and sends gated and use the recovery procedure.

Defaults are those in the [retention and recovery contract](../specs/006-production-portfolio-release/contracts/recovery-and-retention.md). Changing retention affects historic availability. Protected pending, retry, replay and unresolved work stays recoverable. Receipt protection lasts 90 days independently of eligible 30-day payload expiry. Rotate digest keys using versioned key material. Keep keys that are required by unexpired receipts or a restorable backup.

Production admission uses bounded PostgreSQL counters. Verify changes to `HOOKRELAY_{APP,WORKSPACE,INSTALL}_{EVENTS_PER_MINUTE,OUTSTANDING,PAYLOAD_BYTES,RETAINED_EVENTS}`, `HOOKRELAY_MAX_FANOUT`, `HOOKRELAY_MAX_ENDPOINTS`, `HOOKRELAY_INGRESS_{GLOBAL_REQUESTS_PER_MINUTE,REQUESTS_PER_MINUTE}`, and `HOOKRELAY_PUBLISH_BODY_TIMEOUT_SECONDS` against the measured capacity envelope. Fixture-only settings stay in isolated rehearsal configuration. Retention durations can be tuned with `HOOKRELAY_{PAYLOAD,DELIVERY,DIAGNOSTIC,AUDIT}_RETENTION_DAYS` while preserving the fixed receipt guarantee.
