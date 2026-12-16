# Phase 7 production Compose rehearsal

Observed on 2026-12-10 using Docker Desktop Linux ARM64 with Docker Compose v2.31.0 in the isolated `hookrelay-prod-rehearsal` project. The checks used generated disposable secrets and Caddy's local CA. The development Compose file was untouched, and the rehearsal only bound 18080, 18444, and 18443 to host loopback.

| Check | Observation |
| --- | --- |
| Configuration | Production template parsed with placeholders. Resolved rehearsal configuration passed `production/bin/check-compose hookrelay-prod-rehearsal rehearsal`. Docker allocated an available subnet for the dedicated worker egress bridge. |
| Image builds | API and separate demo and operator images built for Linux ARM64. The existing large frontend chunk warning was informational. |
| Startup | PostgreSQL, Redis, Caddy, the API, the worker, and both static sites reached healthy status. The one-shot migration completed on the isolated database before service startup. The API and worker reloaded their updated images while PostgreSQL and Redis stayed healthy. |
| Gated HTTPS | `production/bin/check-ingress gated` passed with the served rehearsal CA. Public demo and ingress stayed gated, private loopback health remained reachable, and an unknown hostname could not establish trusted TLS. |
| Open HTTPS on loopback | Staged and validated the Caddy configuration before reloading it. `production/bin/check-ingress public` passed for demo serving and CSP, canonical publish routing, rejected unauthenticated publishing, private management/header spoofing denials, and disallowed path variants. |
| Release tooling | `production/bin/check-release-test` and `production/bin/check-recovery` passed. YAML syntax checks passed for Compose files and workflows. |

The gated ARM64 benchmark project recreated only its PostgreSQL and Redis containers. Before and after recreation, PostgreSQL returned 46,688 events with the same sorted ID fingerprint. Redis recovered a temporary marker through its persistence layer. Both services reached healthy state and the remaining stack reported healthy. Project-scoped teardown with data retained and Linux AMD64 runtime verification still need candidate evidence.

Hosted CI, host firewall rules on the eventual Linux host, external reachability, certificate renewal, OCI capacity, and live cost checks require separate evidence. The candidate must pass the [deployment and promotion checks](../contracts/deployment.md) before public exposure.
