# HookRelay production operations

The production stack uses a distinct Compose project and data mount. It leaves the repository's development Compose, test receiver and other Docker projects independent. See the [deployment contract](../specs/006-production-portfolio-release/contracts/deployment.md) for sizing and published Oracle Always Free allowances. Public deployment, certificate issuance, cloud capacity, quotas and cost remain separate owner-approved gates.

## Rehearse locally

Use Docker with Linux containers, Compose, Bash, Python 3.11+, OpenSSL and curl. The loopback-only rehearsal uses 18080, 18444 and 18443. Check availability and choose alternate unused bindings in the generated out-of-repository file if needed. When changing the operator binding, update both the operator origin and authority. Keep the Caddy container's private port at 18443. If changing the public rehearsal HTTPS port, update its redirect suffix to match.

```sh
export HOOKRELAY_REHEARSAL_ENV="$(production/bin/setup-rehearsal)"
rehearsal() {
  docker compose --project-name hookrelay-prod-rehearsal --env-file "$HOOKRELAY_REHEARSAL_ENV" \
    --file production/compose.yaml "$@"
}

rehearsal --profile maintenance config --format json |
  production/bin/check-compose hookrelay-prod-rehearsal rehearsal
rehearsal --file production/compose.build.yaml build api frontend-demo frontend-operator
rehearsal up -d --no-build --wait postgres redis
rehearsal run --rm --no-deps migrate
rehearsal up -d --no-build --wait api worker frontend-demo frontend-operator caddy
rehearsal cp caddy:/data/caddy/pki/authorities/local/root.crt "$(dirname "$HOOKRELAY_REHEARSAL_ENV")/root.crt"
production/bin/check-ingress gated "$(dirname "$HOOKRELAY_REHEARSAL_ENV")/root.crt" 18444 18443
```

Use the current checkout and fixture-only key files. For HTTP smoke verification use the provided CA and explicit DNS mapping for `demo.hookrelay.test` and `publish.hookrelay.test`. Dedicated browser profiles should trust only the verified rehearsal CA. Start with gated ingress. Test opening and retracting the rehearsal proxy using the same staged workflow as production.

```sh
config_dir="$(dirname "$HOOKRELAY_REHEARSAL_ENV")/caddy"
install -m 0644 production/caddy/Caddyfile.public "$config_dir/Caddyfile.next"
rehearsal exec -T caddy /usr/local/bin/hookrelay-caddy validate /etc/caddy/hookrelay/Caddyfile.next
mv "$config_dir/Caddyfile.next" "$config_dir/Caddyfile"
rehearsal exec -T caddy /usr/local/bin/hookrelay-caddy reload
production/bin/check-ingress public "$(dirname "$HOOKRELAY_REHEARSAL_ENV")/root.crt" 18444 18443
production/bin/check-release-test
production/bin/check-recovery
```

When the rehearsal is complete, run `rehearsal down` without volume removal. Use distinct data and secret directories for a new rehearsal. Review your prior rehearsal volumes separately when their data has no further value.

## Live prerequisites

- Account owner approval for a specific VM and resource set. Verify home-region A1 capacity, eligible OS, architecture evidence, free allowances, calculated image, disk, storage and egress costs, and idle reclamation before choosing OCI. The estimate is USD 0 within verified allowances.
- Docker Engine 28 or later and Compose, an attached, persistently mounted data disk, protected control files, a separate backup failure domain, a tested time source, and restricted SSH. Open 80/443 for the proxy and permit SSH only to approved operators. Run `production/bin/check-host /srv/hookrelay/data` and verify there is no external reachability to 18443, Rails, PostgreSQL or Redis.
- Two owner-controlled DNS labels for the demo and machine publishing. A free DDNS provider can supply names. Check current address and DNS plus ACME renewal. Operator access is loopback-only through restricted SSH and requires a valid operator session. Exchange the public CA fingerprint through a trusted path and scope its trust to a dedicated browser profile.
- A reviewed `release.env` based on [.env.example](.env.example), a [release manifest](release-manifest.example), verified candidate digests, explicit rollback compatibility, and one authorized real HTTPS synthetic receiver. Protect `/etc/hookrelay/secrets` with a private 0700 directory. Compose mounts files directly, so make each selected file readable by its container process while the host directory protects the source. Avoid putting secret values in the manifest, build arguments, repository or console. Generate distinct passwords and keys.
- Required secret files in that directory are `db-admin-password`, `db-runtime-password`, `db-migration-password`, `db-backup-password`, `redis-password`, `redis-acl`, `secret-key-base`, `encryption-primary`, `encryption-deterministic`, `encryption-salt`, `private-proxy-token`, `publish-digest`, and `previous-publish-digest-keys`. Use cryptographic randomness. The Redis, private proxy and current receipt secrets each require 64 hexadecimal characters. `secret-key-base` should use 128 hex characters. The previous digest-key file contains an empty JSON object for first install, or the reviewed retained versions after rotation. Use the PostgreSQL initializer only for a new data directory. For existing databases, coordinate explicit role password changes and application restart before replacing the required files.
- The Redis ACL uses `user default on #SHA256_OF_REDIS_PASSWORD ~* &* +@all`. Calculate that digest over the password's value without a trailing newline, as in `setup-rehearsal`. Keep both files in sync. Use the [recovery runbook](backup-and-restore.md) for separate key custody, rotation horizons and restore. Protect private CA key data and keep a reviewed procedure for replacing the CA.
- Verify the actual project worker bridge policy on Linux. The application independently enforces destination and TLS safety. The host policy blocks private and reserved IPv4 addresses and the host public address from the dedicated worker bridge before permitting public TCP, preserving configured HTTPS destination ports. The worker bridge disables IPv6. Its embedded DNS forwarding is provided by Docker. Review the egress policy for each authorized host and persist it using that host's managed firewall procedure. Never apply a production host firewall policy to the developer's Docker environment.
- Local checks, backup/restore requirements and private live checks must pass before the operator promotes public ingress. Keep GitHub production deployment disabled. The protected image-publishing workflow is opt-in through owner configuration of required reviewers and branch restrictions on `image-publishing`, then `HOOKRELAY_IMAGE_PUBLISH_ENABLED=true`. It publishes only. No production host credentials belong in GitHub.

## Manual release

Run from the exact reviewed candidate checkout. Use a single maintainer change window and the [release evidence checklist](release-checklist.md).

```sh
prod() {
  docker compose --project-name hookrelay-prod --env-file /etc/hookrelay/release.env \
    --file production/compose.yaml "$@"
}
prod --profile maintenance config --format json | production/bin/check-compose hookrelay-prod production
prod pull
prod up -d --no-build --wait postgres redis
```

Install the gated Caddyfile at `/etc/hookrelay/caddy/Caddyfile` for a fresh host. For an upgrade, first stage and reload gated ingress using the procedure below. Verify gates externally. Stop new operator mutations, and take a verified pre-release backup if a migrated database already exists.

```sh
production/bin/backup --env-file /etc/hookrelay/release.env --reason pre-release
prod kill --signal TSTP worker    # existing deployment only, quiet Sidekiq
prod stop -t 60 api worker      # existing deployment only
prod run --rm --no-deps migrate
prod create worker
sudo production/bin/worker-egress --apply YOUR_APPROVED_VM_IPV4
sudo production/bin/worker-egress --check YOUR_APPROVED_VM_IPV4
prod up -d --no-build --wait api worker frontend-demo frontend-operator caddy
prod ps
```

For a first release, create and verify its off-host backup after the migration. For a migration requiring a quiet snapshot, take a final snapshot after drain. Verify planned schema, operator access and revocation, private health, workers, backup restore, rollout and rollback, and one signed send to the approved receiver. Review custody and rotating roles before cutover. Record evidence for the exact digests and config under review.

Run the `prelaunch` evidence check described in the release checklist before opening public routes. Stage and validate the opened Caddyfile only after explicit promotion approval. Confirm external certificate, anonymous demo, valid-key publish, invalid-key rejection, management denial and safe pending delivery. The exact same method with `Caddyfile.gated` retracts public access.

```sh
sudo install -m 0644 production/caddy/Caddyfile.public /etc/hookrelay/caddy/Caddyfile.next
prod exec -T caddy /usr/local/bin/hookrelay-caddy validate /etc/caddy/hookrelay/Caddyfile.next
sudo mv /etc/hookrelay/caddy/Caddyfile.next /etc/hookrelay/caddy/Caddyfile
prod exec -T caddy /usr/local/bin/hookrelay-caddy reload
```

If any launch smoke check fails, retract public access and stop new application writes. For a compatible schema, switch to the previous approved checkout and manifest, pull their known immutable digests, and start the previous services after private validation. Keep production gated before reopening. When no predecessor exists or schema compatibility is unknown, keep public access gated and workers stopped. Rehearse the documented forward fix or approved side-by-side restore. Protect accepted work and reconcile receiver acknowledgments before beginning any restored dispatch. The rollout and rollback commands preserve volumes and data.

## Operations

Use [troubleshooting](troubleshooting.md), [backup and restore](backup-and-restore.md), the [retention release procedure](retention.md), [hosting decision](hosting.md), [private operator access](../docs/security/operator-access.md), and the [evidence checklist](release-checklist.md). Local checks provide candidate evidence. OCI capacity, actual costs, off-host recovery, approved signed production delivery and external smoke require observed live evidence.

### Starting storage budget

The admission envelope is 100,000 retained events and 2 GiB of retained payload bytes across the installation, 60,000 and 512 MiB per workspace, and 25,000 and 256 MiB per application. These limits cover admission usage. PostgreSQL also stores indexes, delivery attempts, replay receipts and WAL. The sampled historical and ingestion rehearsal measured approximately 149 MiB of PostgreSQL database files, excluding WAL. Use the 50 GB data volume as the starting budget and preserve the 70% warning and 80% admission-hold thresholds until a representative run measures the full footprint. Account for Redis persistence, Docker logs and encrypted staging in the volume on which each actually resides.

The backup script caps each encrypted archive at 1 GiB. Seven daily archives and one pre-release archive budget up to 8 GiB plus manifests and any temporary upload overlap. Check actual archive size and object expiry before allowing daily uploads against a 10 GB Standard storage allowance. Keep the data volume, retention limits and free-tier decision provisional until the stable Linux workload and independent restore qualify them. See the [performance measurements](../specs/006-production-portfolio-release/evidence/performance.md).

The [2026-12-11 local recovery rehearsal](../specs/006-production-portfolio-release/evidence/retention-recovery.md) verified encrypted same-host restore mechanics, retained a pending delivery, and left recovered dispatch stopped. It does not satisfy independent failure-domain recovery or prior-release compatibility. Keep an approved previous image available by immutable registry digest before a real upgrade; a local build tag can replace the only cached reference.
