# Phase 7 local release handoff

Status is **hold for public release**. These are observations from isolated rehearsal snapshots of the working tree. The release checker requires fresh evidence tied to a reviewed source revision, immutable images, configuration and schema.

| Area | Local result |
| --- | --- |
| Backend | 347 RSpec examples, zero failures. RuboCop and Brakeman passed. The local Ruby advisory database found no known vulnerabilities. |
| Frontend | 43 Vitest tests. TypeScript, ESLint, Prettier, the locked dependency audit and production builds passed. Seven existing browser regressions, three private operator browser cases and three demo browser cases passed. |
| Access and egress | Trusted loopback TLS verified public route allowlists, private operator scopes, immediate grant revocation, and a separately built static demo. The isolated controlled receiver verified 6,640 load-profile signatures. |
| Intake and recovery | The full workload accepted 3,300/3,300 publishes at 41.01 ms p95. During the Redis outage, ten accepts persisted twenty intents. All resumed within seven seconds after Redis recovered. A separate worker SIGKILL drill retained all twenty new intents and delivered them within five seconds of restart. |
| Data, restore and rollback | PostgreSQL migrations ran locally. Encrypted same-host restore completed in 6.72 seconds and all 18 table hashes matched. A deliberately invalid image was rejected and the saved compatible local image resumed with volumes preserved. |
| Historical reporting | On local production Compose caps, a rerun and a fresh synthetic cohort each passed 80 of 80 browser reads within two seconds. Slowest passing run was 143 ms. An initial overview timeout remains under observation. |
| Sampled load repeat | 3,297 of 3,300 publishes returned 202. Both latency targets were missed. PostgreSQL timestamps spanned more than three hours during a roughly ten-minute client-monotonic run. Capacity qualification needs a stable Linux host. |

Remaining evidence includes the independent failure-domain restore, peak resource sampling and final target-host sizing, a five-participant demo walkthrough, hosted CI for the exact publish candidate, owner-approved OCI capacity and costs, gated live verification and an authorized real signed delivery. Public ingress remains gated. No hosting resources were provisioned and no deployment workflow was activated.

See the [individual observations](README.md), the [checklist](../../../production/release-checklist.md) and [task status](../tasks.md).
