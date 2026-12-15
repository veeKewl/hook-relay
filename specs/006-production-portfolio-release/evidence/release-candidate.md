# Phase 7 release candidate status

**NO-GO for public release.** The current working tree has local rehearsal evidence. Candidate identity requires a reviewed commit, immutable image digests, schema version and deployment configuration hash.

| Gate | Status |
| --- | --- |
| Hosted CI and published artifact verification | Pending a reviewed commit on GitHub. See [hosted CI evidence](ci-release.md). |
| Remaining local fault and rollback coverage | The isolated rehearsal verified component failures and a compatible predecessor. See the [local handoff](release-local.md) for pending combinations. |
| Stable capacity qualification | Capped dashboard runs passed twice. The sampled repeat of the steady workload missed target latency and its database timestamps had repeated long gaps. Requalify on a stable Linux host. [Performance evidence](performance.md) |
| Independent backup restore | The encrypted same-host restore verified data integrity. Repeat from a separate failure domain with the original host treated as unavailable. |
| Five-person demo walkthrough | Materials are ready. Record five actual participant observations and score them against the acceptance criteria. [Walkthrough materials](demo-walkthrough.md) |
| Cloud eligibility and costs | Preferred OCI A1 shape fits the published free allocation when the full allowance remains available. The tenancy, capacity, console estimate, DNS names and independent storage still require verification. [Hosting decision](../../../production/hosting.md) |
| Live service and public exposure | Pending owner authorization, gated verification on the chosen host, an authorized signed HTTPS delivery, and separate launch approval. There is no deployed public URL. |
