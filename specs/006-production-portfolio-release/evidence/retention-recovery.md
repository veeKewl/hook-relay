# Same-host encrypted recovery rehearsal — 2026-12-11

Scope: synthetic local Docker Desktop ARM64 only. No cloud resource, production deployment, off-host object store or external receiver request was used. Source project `hookrelay-prod-rehearsal`; recovery project `hookrelay-restore-candidate`. The source worker was stopped before adding fixtures and remains stopped. Recovered application services were never started.

## Observed backup and restore

The source environment was generated in a temporary directory outside the repository. Recovery used a fresh directory with dedicated PostgreSQL and Redis paths, a `.hookrelay-restore-only` marker, private staging, and a fixture-only age identity. The rehearsal used Python 3.14 and an isolated copy of age 1.4.0. The separate synthetic object-store directory was on the same host.

Commands (with the fixture age binary directory prepended to PATH):

```sh
production/bin/backup --env-file "$SOURCE_ENV" --reason pre-release
production/bin/restore --env-file "$RECOVERY_ENV" \
  --backup-id 20261211T051632Z-8768d2a33919 \
  --project hookrelay-restore-candidate --verify-only
production/bin/check-recovery
production/bin/check-release-test
```

| Observation | Result |
| --- | --- |
| Object ID | `20261211T051632Z-8768d2a33919` |
| Snapshot UTC | `2026-12-11T05:16:32.686064+00:00` |
| Verified upload UTC | `2026-12-11T05:16:33.345289+00:00` |
| Verified restore UTC | `2026-12-11T05:16:49.271134+00:00` |
| Backup elapsed | 0.613 seconds command elapsed |
| Restore elapsed | 6.724552 seconds recorded by restore command |
| Ciphertext bytes | 74,507 |
| Ciphertext SHA-256 | `3913638ac701d0d084f4f2af2430eb163babaff7a0cbf54c682c9401c52273b7` |
| Schema | `20261210020003` |
| Storage classification | `same_host_rehearsal` |

Exact counts and sorted full-row hashes (`md5(row_to_json(row)::text)`, aggregated in sorted order) matched for every one of 18 public tables immediately after restore. Nonempty application data comprised 1 workspace, 1 application, 1 endpoint, 1 subscription, 2 events, 2 publish receipts, 1 pending delivery and 10 admission usage rows. Schema metadata included 31 migration rows and 2 internal metadata rows. Ownership foreign keys, event IDs, receipt identity/digests, and encrypted endpoint ciphertext therefore matched byte-for-byte. The source fixture key decrypted successfully before backup. Recovery reused the escrowed fixture encryption keys; independent restored application decryption was not executed because recovery stayed database-only. No operator sessions, memberships, delivery attempts or replay chronology existed in this small fixture, so their operational recovery remains unproven here.

No source writes occurred between the final snapshot and row comparison; observed synthetic committed-row loss was zero. This is not a measured daily backup RPO. `compose ps --all` for the recovery project showed PostgreSQL alone, healthy, without host ports. Its only project network is the Compose internal data network. No worker, API, Redis, proxy or receiver was started there. Source dispatch is also paused; do not start it without deleting or reconciling the deliberately pending synthetic fixture.

`check-recovery` passed corruption, production-target, missing-marker and missing-key refusal cases. `check-release-test` passed matching evidence and rejected missing, failed, stale and mismatched evidence. These are contract tests, distinct from the actual encrypted restore above.

## Candidate and release failure observations

The source initially ran an older image whose publisher failed while creating the fixture. The candidate API was rebuilt and recreated locally. Its image config was `sha256:13e80be35fee3dfeb3ab5429d6b41ce149e4120fa404489bb0bc489e45b28693`; build manifest list was `sha256:0e2f1395052370d40c4f543f889e176c99e368c8ea1ceaab4159d34e38b0968a`. The current publisher then accepted the second synthetic event, wrote its receipt, and retained one pending delivery while the worker stayed stopped. These are local build identities, not published release digests; backup manifests currently report Compose image references rather than resolving their digests.

`check-compose hookrelay-prod-rehearsal rehearsal` passed for the maintenance-profile rendered configuration. `check-ingress public ROOT_CA 18444 18443` passed with explicit loopback DNS mapping and the rehearsal CA. The documented `Caddyfile.next` validation, rename, and reload procedure then retracted ingress. `check-ingress gated ROOT_CA 18444 18443` passed, including private liveness. Ingress remains gated.

A one-off candidate with `HOOKRELAY_PUBLISH_DIGEST_KEY_FILE=/missing` exited 1 with `Invalid secret input for HOOKRELAY_PUBLISH_DIGEST_KEY` before Rails startup. The known-good API stayed healthy and gated checks still passed; data mounts were retained.

An attempted previous-image rollback was refused: the prior image ID (`e1b5951f…`) was no longer cached after rebuilding the local tag. `up --pull never` reported `No such image`; the running known-good candidate remained healthy. No compatible prior-image rollback is claimed. No previous approved release manifest exists for this first-release rehearsal, and incompatible-schema execution was not attempted. Keep ingress gated and dispatch stopped for unavailable or unverified predecessors, as required by the runbook. Neither this failure nor config retraction substitutes for an operated compatible prior-release rollback.

## Remaining gates

Independent failure-domain/off-host restoration remains **pending**. This rehearsal also does not prove retention cutoff/concurrent cleanup, restored session revocation, post-snapshot receiver reconciliation, key rotation, daily scheduling, full application recovery, or prior compatible-image rollback. Those require their separate tests or observed rehearsals. Public promotion and full Phase 7A qualification remain blocked by missing independent recovery and other release evidence.
