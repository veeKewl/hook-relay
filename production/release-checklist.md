# Phase 7 release evidence

Use one reviewed release manifest and one evidence record for the exact candidate. Record the source SHA, all image digests, configuration SHA-256, schema version, backup ID, maintainer, and observation times. Use repository- or release-relative evidence files that contain observations without credential values or payloads. Record a decision of `hold`, `allow`, or `rollback`. Keep the prior manifest and reviewed schema compatibility with the record.

| Phase | Gate identifiers and required evidence |
| --- | --- |
| Local | `automated_checks`, `security_review`, `authorization_and_signing`, `compose_and_ingress`, `migration_and_local_rollback`, `failure_recovery`, `capacity`, `same_host_restore`. Record exact passing commands, test outputs and candidate IDs. A same-host restore is rehearsal evidence only. |
| Demo | `demo_isolation`, `demo_accessibility`, `walkthrough`, `public_documentation`. Include two-context tests, actual participant counts, and candidate browser behavior over HTTPS. |
| Live | `off_host_restore`, `hosting_and_cost`, `explicit_owner_approval`, `private_live_health`, `live_rollback`, `verified_live_delivery`, `external_launch_smoke`. Keep independent receipt and matching signed history while real data and credentials stay private. |

Record each gate's `status` as `passed`, `failed`, or `unverified` with `owner`, an ISO 8601 UTC `observed_at`, and nonempty `evidence_paths`. Include `blocking: true` on additional release-blocking observations. The checker requires attributable evidence for the specified phase, matching release identifiers, and observations from the preceding 14 days. Keep checks fresh after rebuilding or changing configuration.

```sh
production/bin/check-release --phase local --manifest release-manifest.json \
  --record release-evidence.json --evidence-root /path/to/reviewed/evidence
```

Check `local` and `demo` independently before asking for live approval. Before opening public routes, run the `prelaunch` phase. It requires local and demo evidence, the independent off-host restore, all gated live evidence, and a recorded `allow` decision. Run the full `live` check after external launch smoke. An unavailable off-host result leaves full Phase 7A and the public gate open while local preparation continues. If launch smoke fails, gate public traffic immediately. A passing local or demo check leaves the live gates open until observed.
