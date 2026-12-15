# Phase 7 evidence

Record the source revision, candidate image digests, configuration hash, schema version, evidence owner, UTC time, scoped project, check, expected and observed result, and any unresolved blocker. Use local rehearsal, independent restore, or live as separate environment labels. Passing results apply to the recorded candidate. Keep application and webhook credentials, payloads, replay confirmation tokens, and backup encryption material out of this directory.

The implementation lead owns schema serialization. Operator migrations use the 202612100100 series. Admission and receipt migrations use the 202612100200 series. Infrastructure verification uses an isolated Compose project. Private management and outbound transport are reviewed against the maintained route inventory.

The [local handoff](release-local.md) summarizes observed results. The [candidate status](release-candidate.md) and [hosted CI record](ci-release.md) track the remaining release gates.
