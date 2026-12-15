# Phase 7 Local Validation Quickstart

Run this guide after implementation using the exact candidate revision. The repository commands below exist unless identified as planned Phase 7 interfaces. Run the production rehearsal before requesting cloud access. Keep a sanitized evidence record with test commands, revision, image digests, hardware or cgroup limits, environment, timestamp and observed result.

## 1. Run repository gates

Use the repository's pinned Ruby and Node/pnpm versions. Install dependencies under the existing project-local paths. Prepare a disposable PostgreSQL test database and the Chromium browser-test fixture as described in the [repository README](../../README.md) and [current CI workflow](../../.github/workflows/ci.yml). Confirm the test database and browser fixture are separate from development or production data.

```bash
(cd backend && bundle exec rspec)
(cd backend && bundle exec rubocop)
(cd backend && bundle exec brakeman -q)
(cd backend && bundle exec bundle-audit check --update)
(cd frontend && pnpm typecheck)
(cd frontend && pnpm lint)
(cd frontend && pnpm format:check)
(cd frontend && pnpm test)
(cd frontend && pnpm test:e2e)
(cd frontend && pnpm build)
(cd frontend && pnpm audit)
```

Expected results are green required gates and no unresolved production-blocking security findings. Record justified exceptions with review and applicability. Run the new production image build and boot matrix on ARM64 and AMD64 where feasible. Require native or target-equivalent ARM64 boot verification before choosing OCI A1. Inspect image layers, built JavaScript, logs, and release artifacts for fixture and production credential leaks. Check the real and demo files are packaged separately.

## 2. Rehearse the production stack locally

Use a disposable Linux VM or a dedicated local Docker project with Docker Engine 28 or newer and Compose v2. Copy the planned production env example to an owner-restricted rehearsal file outside the repository, set unique project-local volume paths, and provide disposable secrets and candidate images only. Use local root trust scoped to the rehearsal clients and approved local host overrides for both public virtual hosts. Keep existing projects and development data intact. Check the local bindings are free, retain port 3000 for other applications, and explicitly choose alternate loopback bindings if needed.

The production configuration and release service names below are Phase 7 deliverables. Use the [deployment contract](contracts/deployment.md) for variables, initial pull/build, and safe scope. From the repository root, with an explicit configured rehearsal env file:

```bash
rehearse() {
  docker compose --project-name hookrelay-prod-rehearsal \
    --env-file "${HOOKRELAY_REHEARSAL_ENV:?Set an isolated rehearsal env file}" \
    --file production/compose.yaml "$@"
}
rehearse config --quiet
rehearse up -d --wait postgres redis
rehearse run --rm migrate
rehearse up -d --wait api frontend-operator frontend-demo caddy
rehearse up -d --wait worker
rehearse ps
```

Use local-demo and local-ingest TLS virtual hosts on `127.0.0.1:18444`, HTTP rehearsal on `127.0.0.1:18080`, and operator HTTPS on `127.0.0.1:18443` by default. For an isolated rehearsal only, use its local gate mode to expose the simulated public routes on loopback. Verify liveness/readiness, role grants, sanitized health, restart policies, shutdown time limits, migration failure gating, and project-isolated mounts. Confirm data and direct service ports are absent on the host. Recreate services without deleting their mounts and verify that database and Redis data survive. Exercise build/boot with one required secret omitted and observe refusal without secret values in the error output.

Validate existing development commands independently with their original Compose file, port mappings and opt-in receiver. Scope rehearsal teardown with `rehearse down` after capturing evidence. Keep named volumes for replay unless they were explicitly designated disposable and their removal authorized.

## 3. Verify ingress, demo and signed delivery

Use a named maintainer provisioned operator, two isolated workspaces and two applications in one workspace. Follow the [access contract](contracts/access-and-demo.md) for session paths, cookies, CSRF handling, examples, and route matrix.

1. From the public-side test vantage, verify that only the ingest hostname permits exact v1 machine publishing with a valid application key. Check missing, revoked and cross-scope credentials. Try real dashboard, management, health and private-origin hosts through the public listener, including with a valid operator cookie. Verify safe denial and zero management data.
2. From the private origin, sign in and switch between authorized workspaces. Test tenant-bound lists, aggregates and replay alongside denied cross-tenant calls. Revoke membership and account in separate cases and test the very next request. Verify expiry, logout, credential rotation, CSRF rejection, and cookie flags. With a valid ordinary operator session, expect 403 from detailed readiness. Check that a granted maintainer can access it and loses access on the next request after revocation. Verify separately that service probes return only minimal status.
3. Exercise the anonymous demo in two clean contexts and one context without storage. Walk fixture success, transient recovery, exhausted failure and manual replay. Inspect clearly marked synthetic request/response data. Reset during a pending simulated retry and compare history/statistics with the original fixture. Confirm zero demo API/receiver writes and no outbound browser connections after assets load.
4. Run request and transport tests with mocked DNS, clock and receiver responses across initial, retry and replay entry points. Require DNS resolution followed by a pinned approved network address, TLS hostname checking, actual peer verification, bounded 2-second DNS/5-second connect/10-second total deadlines, bounded reads, and zero sends to prohibited targets or redirects. Keep private/metadata/redirect test cases stubbed. Check secret rotation, signed exact bytes and timestamp, and redaction for diagnostics and failures.
5. For end-to-end rehearsal, run a controlled synthetic HTTPS receiver in an explicitly isolated test network. Resolve its test hostname to a public-class fixture address assigned inside that network, with no route to the real internet or another project, and trust its fixture CA only in rehearsal. Preserve the production address policy. Verify the bounded sequence and receiver signature and compare event, delivery, attempt, and correlation evidence. The existing development-only receiver can separately exercise unchanged development behavior.

## 4. Rehearse failure, backup and rollback

Use the [recovery contract](contracts/recovery-and-retention.md) for seed conditions, backup and fresh-project restore commands. Exercise API restart; worker termination before authorization and during a send; Redis unavailability, queue loss and backlog; database interruption; HTTP 500, timeout, duplicate job and interrupted retry scheduling. Verify ten sampled due items resume within two minutes of healthy prerequisites, and record exactly what each receiver and attempt shows. Validate quota contention, near-limit and oversized requests, payload-retention boundaries and repeated receipt cleanup using controlled clocks.

Take an encrypted backup of synthetic data. Verify checksum and restore to a fresh project with the worker disabled and egress isolated. Time the process, compare selected tenant-scoped records and validate key availability. Repeat with corrupt ciphertext and a missing key. Verify that historical sessions do not become valid again after restore. If the rehearsal uses storage in the source host’s failure domain, record the result as rehearsal evidence and keep the off-host criterion pending. Complete the local checkpoint and continue local demo preparation. Passing Phase 7A in full and opening public traffic require a timed restore from encrypted storage that survives loss of the source host.

Deploy a compatible prior release after intentionally failing candidate readiness. Check the private/publish gates stay closed, the exact previous digests resume healthy operation, and retained records and accepted work are accounted for. Rehearse the incompatible-schema stop path separately. Resume only after the recovery decision and checks in the deployment contract.

## 5. Measure capacity and diagnose faults

Set the environment to the planned OCI envelope before benchmarking. Record CPU architecture, vCPU/memory caps, database and queue pool sizes, concurrent workers, image digests, fixture size, install quotas, receiver sequence and timings, host disk and backup size. Run five accepted events/second for ten minutes with up to two subscribers/event and a 30-second burst at ten events/second. Use near-cap valid payloads in a separate bounded run and compare normal and deep histories on the 10,000-delivery/30,000-attempt fixture. Repeat after relevant changes.

Capture p50/p95/p99 acceptance and initial-send latency, achieved throughput, maximum concurrent deliveries, backlog age/depth and time to drain, peak CPU/memory/disk, connections, and representative query plans. Targets are 95% acceptance in one second, 95% initial starts within ten seconds in steady load, 19/20 dashboard runs within two seconds, and drain within two minutes. Record the observed capacity and headroom, even on failure. Account for WAL, logs and encrypted staging when defining storage guards; compare seven daily ciphertext objects plus pre-release allowance with the approved bucket budget.

Verify lightweight private operational signals with induced faults:

| Signal | Initial trigger to calibrate | First response |
| --- | --- | --- |
| API / errors / PostgreSQL | Readiness fails twice or 5xx exceeds 2% over five minutes with a meaningful sample | Inspect correlation IDs, proxy and API logs; check the current release and pool/connectivity before promotion. |
| Sidekiq / Redis / due backlog | Worker heartbeat absent for 60 seconds, queue oldest due item over 60 seconds, or repeated failed jobs | Check the worker and Redis, compare queue age with database due-work counts, and confirm sweeper recovery when service returns. |
| Delivery success / failure | Observe counts, recent failure spike and pending retry age against the baseline fixture | Inspect receiver status categories and aggregate health privately. Compare using the documented analytics cohort and denominator. |
| CPU / memory / connection pool | Sustained CPU or memory above 80% of selected budget, OOM, or repeated pool timeouts | Check worker pressure, expensive queries and workload; review or lower admission within the supported profile. |
| Disk / backups | Warn at 70% disk, block new work before the configured hard reserve, or latest verified backup older than 24 hours | Check WAL, logs, volumes, cleanup and archive upload. Preserve already accepted work and verify remote recovery evidence. |

Use the troubleshooting guide to identify each injected cause and trace a correlated delivery within 15 minutes. Record policy thresholds calibrated from the actual run.

## 6. Record release state

Complete the [required release evidence](spec.md#required-release-evidence) and walk the exact [manual release and rollback procedure](contracts/deployment.md). Locally observed passes apply to the rehearsal release and configuration. Record separate statuses for cloud account/resource eligibility, real ARM boot, DNS/TLS, cloud ingress and operator tunnel, off-host bucket access, live health and rollback, and the authorized real receiver. Until the owner approves live activity and those gates are observed, keep them open and describe the remaining evidence.

### Run the isolated HTTPS load tool

The [benchmark overlay](../../production/compose.benchmark.yaml) replaces the worker’s normal egress with an internal network containing the controlled receiver. Use a unique rehearsal project, a disposable database and only loopback proxy bindings. The overlay must never be included in a real release.

1. Run `production/bin/setup-rehearsal`. Add a private `HOOKRELAY_BENCHMARK_DIR` to the generated environment and keep it outside the repository. Create a short-lived rehearsal CA and a server certificate for `receiver.hookrelay.test` with that name in the SAN. Store only `root.crt`, `receiver.crt` and `receiver.key` in the mounted directory. Keep the CA private key separate.
2. Add `--file production/compose.benchmark.yaml` to the rehearsal Compose command. Build the candidate images, start PostgreSQL and Redis, and run the explicit migration. Run `rehearsal run --rm --no-deps api bin/rails production:benchmark:prepare RECEIVER_HOST=receiver.hookrelay.test TOKEN_PATH=/rehearsal-secrets/benchmark.json`. The fixture command writes two synthetic endpoint secrets and an application key to an exclusive owner-only file. Keep the directory writable to the rehearsal API user, and do not print the file.
3. Start the API, worker, receiver, frontends, and Caddy with the overlay. Verify the worker is attached only to internal data, queue, and receiver networks. Copy the rehearsal Caddy CA certificate as in the [operations guide](../../production/README.md) and open the reviewed rehearsal Caddy configuration on loopback only.
4. Run `production/bin/benchmark --fixture PATH_TO_PRIVATE_FIXTURE --ca PATH_TO_CADDY_CA --port 18444 --profile smoke`, then `near-cap` and `steady` using the same arguments. Use the configured alternate loopback port if applicable. Report delivery arrivals with `rehearsal exec -T api bin/docker-entrypoint bin/rails production:benchmark:report APPLICATION_ID=FIXTURE_APPLICATION_ID`. The report and receiver logs omit key and payload material. Compare the number of unique verified delivery IDs against the durable results.

## Observations from the local implementation

Review the [local release handoff](evidence/release-local.md), [security and scope verification](evidence/security.md), [load results](evidence/performance.md), [historical dashboard timings](evidence/historical-reporting.md), and [encrypted restore](evidence/retention-recovery.md) before replaying a drill. These results are from disposable rehearsal environments. Recheck the corresponding gates against the reviewed release revision and digest manifest.
