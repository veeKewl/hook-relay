# Phase 0 Research — Production Readiness & Public Portfolio Deployment

## Hosting and operating cost

**Decision** — Prefer one Ubuntu LTS Linux ARM64 OCI Ampere A1 Flex VM with 2 OCPUs and 12 GB RAM, 50 GB boot and 50 GB data storage. Retain at least seven daily encrypted logical backups in a private off-host Standard Object Storage bucket. Use HTTPS on two free, owner-approved public DNS names and manual promotion of versioned GHCR digests. Treat USD 0/month as a conditional estimate.

**Rationale** — Oracle's current official terms reviewed on 2026-12-09 publish 1,500 OCPU-hours and 9,000 GB-hours monthly for A1, 200 GB block storage across eligible volumes, and 10 TB/month outbound. A 31-day month at the proposed size uses 1,488 OCPU-hours and 8,928 GB-hours. Oracle documents home-region capacity failures and idle reclamation. Budget conservatively against 10 GB Standard Object Storage and 50,000 monthly requests until actual tenancy limits, bucket use, and object lifecycle are verified. Confirm compute availability, pricing for public addressing and all network/registry line items, ARM64 images, and measured headroom before approval. Single-host interruptions and reclamation are recoverable through off-host backups and the release manifest. [Always Free resources](https://docs.oracle.com/en-us/iaas/Content/FreeTier/freetier_topic-Always_Free_Resources.htm) · [Free Tier terms](https://docs.oracle.com/en-us/iaas/Content/FreeTier/freetier.htm)

**Alternatives considered** — OCI AMD micro has 1 GB RAM and falls below the proposed service budget. A currently available, owner-approved equivalent Linux host remains viable after the same checks. A paid ARM VM is an approval-only fallback. Separate hosted frontend and managed data services would increase integration and cost uncertainty for this scope.

## Access and simulation

**Decision** — Use explicit Caddy listeners and route allowlists. Public demo is static and self-contained. Public event ingestion accepts application-key requests on its own hostname. Real dashboard, management, and operations use a loopback-only HTTPS listener reached through restricted SSH forwarding. Rails uses maintainer-provisioned named identities, revocable database-backed sessions, existing bcrypt for credentials, and CSRF/origin enforcement.

**Rationale** — IP/port segregation blocks public access to private routes before session checks, with app authorization covering all actual tenant access. Demo compile-time adapter selection and a connection-denying browser policy remove dependencies on live data and workers. Distinct origins isolate cookies and simulation storage; Rails keeps the real management experience same-origin. Use Docker Engine 28.0 or newer plus host/cloud firewall checks as reverse-proxy loopback assumptions differ on older releases. [Docker port publishing](https://docs.docker.com/engine/network/port-publishing/) · [Caddy HTTPS](https://caddyserver.com/docs/automatic-https) · [Rails security guide](https://guides.rubyonrails.org/security.html)

**Alternatives considered** — Public operator sign-in conflicts with the agreed routing policy. An external identity provider or VPN adds an external dependency for a few named operators. Shared cookies or stateless credentials complicate immediate revocation. Server-side simulation introduces queue/storage isolation and abuse controls that browser-local simulation avoids.

## Admission and retention

**Decision** — Use the existing PostgreSQL transactional publish and scheduling boundary for durable quotas and keyed idempotency. Use tightly bounded edge/process-level coarse IP throttles as a supplemental admission check. Store a scoped publish receipt and versioned keyed comparison digest for the 90-day period, with eligible payloads pruned at the 30-day default. Keep active history and the relevant response metadata while protection applies.

**Rationale** — Redis failure does not make quota state unavailable or lose a durable publish. Keep an event and fan-out in the same transaction and reuse established due-work recovery. Current payload comparison uses PostgreSQL JSONB equality. Canonical comparison must preserve object order independence, array order and exact numeric equivalence without lossy floating point conversion. Preserve v1 acceptance/duplicate response by serializing the verified equivalent request payload only when stored payload has expired. Protect older query response contracts with an explicitly versioned replacement where an unavailable payload or stricter authorization would change the shape or meaning.

**Alternatives considered** — A process-only quota store allows concurrent oversubscription and restarts reset usage. A Redis-backed application quota widens the queue dependency and violates Redis's constitutional role. Retaining original bodies for 90 days breaks the agreed data minimization. Tombstones containing only the key cannot detect conflicts.

## Operational recovery and immutable releases

**Decision** — Keep PostgreSQL as the restore source of truth. Run a compressed logical backup with client-side public-key encryption and verify remote integrity. Separate restore key custody from the host and bucket write credentials. Redis persists with bounded memory for ordinary restarts and can be rebuilt from durable dispatch data during a disaster. Use digest-locked releases, an explicit singleton migration, fail-closed ingress, and owner-run promotion after a timed restore and rollback rehearsal.

**Rationale** — A backup host loss drill tests portability and RPO/RTO on the chosen stack, including application encryption keys and receipt-digest keys. Restores stay paused and isolated until in-flight/unknown work is reconciled. An explicit migration avoids competing starts and provides a decision point before exposure. Use a schema-compatible prior digest for routine rollback. Where incompatibility prevents this, keep ingress and sends gated and follow adjudicated forward repair or restore, recording potential loss and receiver ambiguity.

**Alternatives considered** — VM snapshots alone couple recovery to provider state and key custody and do not prove logical restoration. Sidekiq as the primary recovery ledger can lose acknowledged work. Mutable image tags or automatic deployment create ambiguity about release identity and promotion approval.
