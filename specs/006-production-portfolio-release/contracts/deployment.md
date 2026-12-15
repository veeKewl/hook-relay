# Production deployment contract

Status: design for implementation. Compose files, release manifests, Caddy templates, and helper commands named here are planned interfaces. Verify them locally before using the runbook on an authorized host.

## Single-host topology

| Service | Exposure and dependencies | Persistence and restart |
| --- | --- | --- |
| `caddy` | Only application ingress. Public HTTP 80 for ACME and HTTPS redirection, and HTTPS 443. Private HTTPS 18443 published only on host `127.0.0.1`. Caddy can reach the API and both static frontends on internal networks. | Persist ACME state and the private CA in a project volume. Mount configuration read-only from its host directory. Validate and reload scoped configuration. The Caddy admin endpoint is container-local. |
| `frontend-demo` | Static, synthetic-only build. The public demo hostname reaches this service. No network route from the demo container to Rails, PostgreSQL, Redis, Sidekiq, or host services. The build makes no programmatic network calls and its CSP sets `connect-src 'none'`. | Immutable asset image with SPA navigation fallbacks. No private data, credentials, or service URLs in its assets. |
| `frontend-operator` | Static operator SPA reachable only via the private HTTPS listener. Same-origin calls reach Rails through Caddy. | Immutable asset image with SPA navigation fallbacks. Keep production credentials out of the build. |
| `api` | Rails/Puma on an internal listener, reached by Caddy. Has database and queue connectivity. No direct host port, webhooks sent from request handlers, or broad external ingress. | Health and startup schema checks. Explicit runtime secrets and finite request and shutdown deadlines. |
| `worker` | Sidekiq and the existing database-backed delivery sweeper. Connects to PostgreSQL and Redis. A dedicated egress interface permits only the outbound traffic required for verified HTTPS webhooks and its resolver. | No host port. Graceful quiet and drain with forced-exit deadline. Database intents remain the recovery record. |
| `postgres` | Private internal data network. Explicit roles and connection budget. No host port. | Named data volume on the mounted data disk, health check and restart policy. Off-host logical backup is required independently of the data disk. |
| `redis` | Private internal queue network used by Rails and Sidekiq. No host port or use as a separate application datastore. | Named data volume, AOF persistence with bounded memory and `noeviction`. Track saturation and restart health. |
| `migrate` | One-shot Rails image with migration credentials and database-only reachability. | Run explicitly before web and worker promotion. Never start migrations from the web entrypoint. |

Use independent internal networks for each frontend, application ingress, data, and queue traffic. Attach only the services that need each network. Caddy needs outbound certificate verification and acquisition. Production worker egress must enforce HTTPS and deny private/non-public and metadata ranges at the network layer where available, while the existing shared transport still validates DNS, the actual peer, TLS, deadlines, and redirect policy. Run rate and quota admission against durable PostgreSQL state so a queue outage can preserve durable intake when its required admission controls remain healthy. Use health checks, resource limits, non-root execution where practical, read-only roots where compatible, bounded log rotation, and project-local restart policies. Production Compose must neither bind-mount the checkout into application containers nor reuse resources from local development.

## Public and private ingress

- Obtain two owner-approved DNS names, one for the public demo and one for machine publishing. Point both to the same eligible VM public address. A free DDNS subdomain per service, such as Duck DNS, avoids buying a domain. Confirm names and DNS control before proceeding. Caddy automates HTTPS with public certificates. Persist its certificate state and check renewal. Restrict HTTP to challenges and redirects for known public hosts. [Duck DNS specification](https://www.duckdns.org/spec.jsp) · [Caddy automatic HTTPS](https://caddyserver.com/docs/automatic-https)
- The ingestion hostname routes only a canonical exact `POST /api/v1/events` to Rails. Every other path/method is rejected, including health and management. Rails independently validates the application bearer key and denies management operations on the public site. Use an ingress-controlled authority and replace untrusted forwarding headers at the boundary. Treat alternate escaped, normalized, or prefixed paths as denials unless they are the one documented route. Bind the demo strictly to static assets and documented SPA routes. Unrecognized SNI/Host values fail closed.
- Operator access uses a named OS account and an authorized SSH local forward to the host loopback HTTPS listener. Restrict SSH keys, source networks and forwarding destinations, with no public operator listener. The separate operator Caddy TLS site uses Caddy's internal CA and a certificate with the IP SAN `127.0.0.1`. Deliver the public CA certificate over verified SSH, confirm its fingerprint with the maintainer, and trust it only in the operator browser profile. Keep the private key on the host. A private network path still requires a valid HookRelay session and current workspace membership. [Caddy internal TLS](https://caddyserver.com/docs/caddyfile/directives/tls)
- In private verification mode, the public sites allow certificate issuance and otherwise stay closed to application traffic. For the exact deployed demo, temporarily admit only an approved verifier source address at the public demo hostname. Match the actual connection IP at Caddy and never trust an inbound forwarding header. Test isolation with fresh browser contexts under that controlled admission, then remove the preview exception during promotion or retraction. Verify a synthetic real send through private operator access before opening public listeners. Switch the public routes to the verified configuration only after sign-off. Then verify the demo and publishing from an external client, also checking that the private listener and routes remain unreachable. Revert to the gated config if a smoke test fails.
- In a production-like local rehearsal, override all host bindings to loopback, with `18080` for HTTP, `18444` for rehearsal HTTPS, and `18443` for private operator HTTPS. Use a local CA and alternate ports if occupied. Names resolve only for the rehearsal client. Project `hookrelay-prod-rehearsal` owns separate volumes and networks. Test browser trust without bypassing TLS validation. Use the root development Compose file and normal project names untouched.

Example private access after approval. Confirm host and CA fingerprints out of band. If the local port is occupied, coordinate an explicitly tested alternate origin before opening the forward.

```sh
ssh -NT -o ExitOnForwardFailure=yes \
  -L 127.0.0.1:18443:127.0.0.1:18443 \
  operator@approved-host
```

Use `https://127.0.0.1:18443` in the dedicated browser profile. Keep key-based SSH and revocable app accounts independent. Host administration uses approved restricted SSH ingress separately from application ports. Use Docker Engine 28.0 or later for the loopback publication boundary and confirm firewall enforcement from a separate host. [Docker port publishing](https://docs.docker.com/engine/network/port-publishing/)

## Initial resource envelope

Planned caps and thresholds are hypotheses for the release workload in SC-008. Record actual peak memory, CPU throttling, PostgreSQL connections, Redis use, disk, and backlog drain. Verify the selected architecture natively, or record emulation only as build evidence. Require a Linux ARM64 build and boot rehearsal before approving the Ampere host. Build and verify AMD64 where feasible.

| Resource | Starting configuration |
| --- | --- |
| Host | 2 Arm OCPUs, 12 GB memory, 50 GB boot disk and 50 GB attached data disk. Mount the data disk persistently and require it to be present before bringing up Compose. Hold at least 2 GiB of memory for the OS, Docker, filesystem cache beyond assigned service caps, and maintenance. |
| CPU | Baseline caps in host CPU units are API 0.6, worker 0.7, PostgreSQL 0.5, Redis 0.1, Caddy 0.1, and 0.05 per frontend. Sum is 2.1 on a 2-CPU host. Validate contention and tune against latency and backlog targets. Schedule migration, backup, and restore checks separately from performance measurements. |
| Memory | API 1.25 GiB, worker 2 GiB, PostgreSQL 2.5 GiB, Redis 0.75 GiB, Caddy 0.25 GiB, each frontend 0.125 GiB. Steady container caps sum to 7 GiB. Allow up to 1 GiB separately for migration or backup helpers, one at a time. Redis `maxmemory` starts at 384 MiB inside its cap, leaving room for AOF rewrite and buffers. PostgreSQL starts with 512 MiB shared buffers and is tuned after measuring. |
| Concurrency | Start with one Puma process, four request threads, a six-connection web pool, Sidekiq concurrency four, and an eight-connection worker pool including sweeper headroom. Allow five connections for migration, backup, and operator diagnostics combined, leaving at least 21 of 40 PostgreSQL connection slots for server reserves and unexpected transient connections. Budget pools across processes before increasing concurrency. |
| Deadlines | Preserve the application's outbound total deadline and startup recovery checks. Begin with a 15-second API request deadline, 30-second API shutdown grace, and 60-second worker shutdown grace. Keep worker termination grace above its explicit quiet/drain timeout. Exercise slow clients, receivers, and process shutdown in the workload. |
| Storage | Separate data and runtime images/log storage. Reserve at least 10 GB on each planned 50 GB filesystem. Rotate container logs at 10 MiB per file with three files per service. Warn at 70% disk usage and stop new admission at the tested unsafe threshold, initially 80%, while preserving accepted work. Size quota counters, retention, backup headroom, images, and logs from measured use. |

## OCI selection and itemized costs

Published terms reviewed 2026-12-09. First choice is an Always Free-eligible Ubuntu ARM64 or Oracle Linux instance on `VM.Standard.A1.Flex`, in the tenancy home region. Published A1 allowance is 1,500 OCPU-hours and 9,000 GB-hours per month, equivalent to 2 OCPUs and 12 GB continuously for up to 744 hours. Check actual home region, free usage and limits, availability domain capacity, OS license line, networking and public IP pricing, and storage classification in the owner's console before choosing the host. Oracle documents potential idle reclamation based on seven days of low CPU, network, and A1 memory utilization. Capacity and continuity therefore need verification even after a successful deployment. Retain off-host backups, release manifests, and a tested migration to another eligible host. [Oracle Always Free resources](https://docs.oracle.com/en-us/iaas/Content/FreeTier/freetier_topic-Always_Free_Resources.htm) · [Oracle tenancy limits](https://docs.oracle.com/en-us/iaas/Content/General/service-limits/default.htm)

| Item | Estimated monthly incremental cost and conditions |
| --- | --- |
| A1 compute and eligible OS | USD 0 conditional on eligibility, actual A1 capacity and remaining aggregate compute allowance. At 744 hours the planned size consumes 1,488 OCPU-hours and 8,928 GB-hours. |
| Block storage | USD 0 conditional on the combined 200 GB published allowance. Planned 100 GB total assumes at least 100 GB of eligible unused capacity. The five published volume backups are optional and separate from the required PostgreSQL logical backups. |
| Off-host backups | USD 0 if encrypted logical backups fit the private OCI Object Storage Standard allowance and API request counts. Target under 8 GB total and fewer than 50,000 monthly requests pending measured sizes. Oracle documents 20 GB combined after Free Trial for Always Free-only accounts, and 10 GB Standard on paid or trial accounts, with additional per-tier allowances. Confirm bucket region, retained versions and restore egress. Store recovery keys separately from the bucket and VM. |
| Network and IPv4 | USD 0 conditional on one eligible public address/VNIC, no paid gateways or load balancers, and the applicable egress allowance. Oracle publishes 10 TB monthly outbound allowance. Approve the live shape/IP charges and use tenancy budgets and usage alarms. [Oracle network pricing](https://www.oracle.com/cloud/networking/virtual-cloud-network/pricing/) |
| DNS and certificates | USD 0 with approved free DDNS labels and ACME certificates. Availability, names and renewal still need live verification. No paid domain or hosted load balancer is required. |
| Container images | USD 0 for sanitized public GHCR packages with owner approval. Private packages depend on account allowances and budgets. Restrict publishing credentials to the registry release job, retain a scoped package read credential only if required, and verify charges before using private packages. [GitHub Packages billing](https://docs.github.com/en/packages/learn-github-packages/introduction-to-github-packages#about-billing-for-github-packages) |
| Total | Target USD 0/month under the documented allowances. No owner tenancy, capacity, checkout, billing, DNS issuance, or usage measurements have been verified. |

Oracle's AMD E2.1.Micro has 1 GB RAM per instance, below the starting single-host envelope. If A1 is unavailable, use another eligible owner-controlled Linux host that meets the verified envelope, or finish locally and defer live release. A paid fallback requires new authorization and fresh cost and capacity verification. For comparison, Hetzner lists CAX21 at EUR 10.49/month before tax and IPv4 in listed European locations, but its smaller memory envelope needs a new rehearsal and backup pricing. Free web-only products that sleep or provide ephemeral storage cannot substitute for a persistent worker, queue, and database. [Hetzner price list change](https://docs.hetzner.com/general/infrastructure-and-availability/price-adjustment/)

## Release artifacts and secrets

A manual release uses immutable API, demo, operator, Caddy, PostgreSQL and Redis image references by digest, source revision, target architecture, a compatible schema range, previous known-good manifest, backup ID, and signed or otherwise reviewed change evidence. Validate image manifests and provenance in CI. Restrict registry publish permissions to a protected manual workflow without a production deploy job. The host pulls the exact digests. Resolve development secrets separately. Never build production secrets into the artifacts.

Use `/etc/hookrelay/release.env` for non-secret image references, hostname and binding settings. Keep the previous manifest and its matching reviewed checkout together under a release-specific host path. Inject referenced secrets as service-specific restrictive files under `/etc/hookrelay/secrets/` or an approved equivalent. Inventory Rails runtime credentials and session signing keys, Active Record encryption keys and salts, PostgreSQL runtime and migration credentials, Redis credentials if enabled, DNS credentials if an update job needs them, backup upload and recovery credentials, and registry pull credentials if needed. Generate unique production values, verify permissions and required settings without printing secrets, and escrow signing-encryption, publish receipt digest keys and backup recovery keys separately. Rotate with the documented key recovery and queued-work compatibility procedure. Keep credentials out of shell arguments, saved history, logs, Compose interpolation output, release archives and environment examples.

## Manual release sequence

Run only after owner authorization, passing local Phase 7A checks, verified host allocation and cost, DNS control, and an approved synthetic webhook receiver. If an independent backup target was unavailable locally, use the gated verification to close the off-host restore criterion. Full Phase 7A evidence is required before opening public application traffic. Run the same sequence with rehearsal configuration and synthetic data before using these commands on any live host. The implementations of the Compose files, scripts and manifests are deliverables of the plan.

1. Verify the approved ARM64/AMD64 OS and Docker Compose versions, data disk mount, host key, allowed ports, DNS ownership, outbound DNS/ACME reachability, and release revision. Keep public sites gated. Record the previous release directory, exact image digests and schema compatibility. No workflow provisions a host, changes security groups or enables public routing.
2. In the reviewed candidate checkout on the host, verify `/etc/hookrelay/release.env` and select the committed gated Caddy template. The deployment owns the Caddy config directory and mounts that directory into the container as `/etc/caddy/hookrelay`. Validate Compose input quietly, inspect the non-secret image list, pull, and bring up the durable dependencies. For a fresh host install the gated template as shown. For an existing deployment, stage, validate, promote, and reload the gated template using the same commands as step 5 before proceeding. Verify that an external unauthenticated client reaches no public application route. Verify the database target and obtain and validate the encrypted pre-migration backup before migrating an existing installation.

   ```sh
   prod() {
     docker compose --project-name hookrelay-prod \
       --env-file /etc/hookrelay/release.env \
       --file production/compose.yaml "$@"
   }

   prod config --quiet
   prod config --images
   prod pull
   # Fresh deployment only. Stage and reload the gated template on an upgrade.
   sudo install -m 0644 production/caddy/Caddyfile.gated /etc/hookrelay/caddy/Caddyfile
   prod up -d --wait postgres redis
   ```

3. For an upgrade, drain Caddy and Rails admission and quiet Sidekiq before stopping `api` and `worker`. Refresh the pre-migration backup with affected processes stopped if the migration requires exclusion of writes. Keep the deployment lock exclusive. Run the migration once, verify schema consistency, then start the exact candidate while public application traffic remains closed.

   ```sh
   prod stop -t 60 api worker
   # Upgrade only. Verify the encrypted off-host artifact before continuing.
   ./production/bin/backup --env-file /etc/hookrelay/release.env --reason pre-release
   prod run --rm --no-deps migrate
   prod up -d --wait api worker frontend-demo frontend-operator caddy
   prod ps
   ```

4. Through private operator access, exercise account/session and application authorization plus worker and database readiness. Verify the deployed demo from the approved verifier address while all other public application traffic remains gated. Publish an approved synthetic event and verify receipt, HMAC signature, matching history, and retry/replay evidence as applicable. For the first release, run the backup command after migration creates the database and verify the encrypted off-host artifact. Complete any pending timed restore from the independent failure domain before promotion. Check service health, required paths, backup metadata, resource caps and previous-release deployability. Leave public application routes closed on any failed gate.
5. Stage the reviewed open config, validate it inside Caddy, atomically promote it, then reload the running proxy. Validate DNS and public certificates from an independent client, anonymous demo isolation and reset, key-authenticated publish, denied invalid key and unauthorized routes, and zero public access to operator or data ports.

   ```sh
   sudo install -m 0644 production/caddy/Caddyfile.public /etc/hookrelay/caddy/Caddyfile.next
   prod exec -T caddy caddy validate --config /etc/caddy/hookrelay/Caddyfile.next --adapter caddyfile
   sudo mv /etc/hookrelay/caddy/Caddyfile.next /etc/hookrelay/caddy/Caddyfile
   prod exec -T caddy caddy reload --config /etc/caddy/hookrelay/Caddyfile --adapter caddyfile
   ```

6. Capture local and live evidence separately. Record the source commit, manifests, platform, health results, expected and actual receiver outcome, backup ID, cost check, and approval timestamp. Avoid payloads and credential material in evidence. Keep the prior manifest and the approved rollback window while monitoring initial production operation.

To retract public access, stage and validate the gated template with the same commands before reloading it. On a failed release, retract public access first and stop admissions and webhook dispatch. For a compatible database schema and an existing known-good release, switch the manifest and Compose/config checkout to that release, pull its recorded digests, revalidate, and start its API and worker after private checks permit it. The first launch stays gated if there is no known-good release. For an incompatible schema, keep public application traffic closed and worker stopped. Use the documented forward fix or the approved backup/restore procedure and reconcile accepted work and possible receiver-side duplicates before resuming delivery. Every operation is scoped to the selected project and preserves the volumes. A database rollback that could discard newer accepted data requires recovery review.


For a compatible rollback after retraction, run these commands from the prior reviewed release checkout, with its release manifest and the same production configuration directory and project. Compare the PostgreSQL and Redis image and mount identities before touching shared data services. If those dependencies require rollback, follow the approved recovery procedure for that release.

```sh
prod stop -t 60 api worker
prior() {
  docker compose --project-name hookrelay-prod \
    --env-file "${HOOKRELAY_PRIOR_RELEASE_ENV:?Set the previous approved manifest path}" \
    --file production/compose.yaml "$@"
}
prior config --quiet
prior pull api frontend-demo frontend-operator worker
prior up -d --no-deps --wait api frontend-demo frontend-operator
# Check private readiness and reconcile outstanding work before restarting sends.
prior up -d --no-deps --wait worker
prior ps
```

Leave public access gated until the prior release passes private checks. Promote its reviewed public Caddy config using the same staging and validation steps. Record every command result and preserve the pre-change database snapshot.

## Promotion evidence

| Local phase | Live phase after approval |
| --- | --- |
| Production builds and manifest checks, loopback-only routing, unrelated Docker workloads unaffected, scan gates, runtime checks, fresh and populated migrations, fault and load matrix, timed restore, known-good rollback, public demo isolation rehearsal. | OCI account and capacity, cost checkout, allowlisted access and DNS, trusted public certificates, actual externally visible routes, live rollback, live synthetic verified send, external demo/publish smoke, quota and backup observations. |

A local pass can qualify a deployment candidate. A live gate remains open until verified on the approved infrastructure.
