# Production troubleshooting

Use the private operator tunnel first. The public publishing hostname exposes only `POST /api/v1/events`; a public 404 on health or readiness is expected. Run `production/bin/diagnose --env-file /etc/hookrelay/release.env` to inspect only the deployment. Use the matching rehearsal file and separate project for local faults. Keep output restricted to maintainers.

| Signal | Initial threshold | First response |
| --- | --- | --- |
| API/Puma liveness and public publish errors | Two failed checks or sustained 5xx on known-good authorized requests | Check scoped Caddy and API health and previous release. Preserve the database and queued work. Gate public access on a release failure. |
| Database or queue readiness | Any failed current probe | Inspect the authenticated maintainer readiness result, then service state and connection budgets. Redis loss can delay dispatch while committed PostgreSQL intents remain recoverable. |
| Worker throughput and queued work | Worker unavailable, oldest due item above 120 seconds during normal operation, or continuing backlog growth after traffic returns to baseline | Check worker health, Postgres and Redis availability, queue rate, resource constraints and sweeper logs. Compare due times to the release workload. |
| CPU or memory pressure | Sustained CPU throttling or RSS above 80% of configured limits | Review scoped container stats. Lower load or worker concurrency and repeat capacity verification before increasing provisioned resources. |
| Persistent storage | 70% warn, 80% initial admission-hold threshold | Check the attached filesystem, log rotation, retention and Redis persistence. Preserve pending work. Pause new admission before reserve is breached. |
| Backup freshness | No verified manifest or verified snapshot older than 24 hours | Inspect the backup timer, authorized writer configuration and bucket capacity. Restore only into a fresh recovery target. |

Correlate a publish request ID to its event, delivery and attempt identifiers in the private structured logs and authorized dashboard. Distinguish a receiver error, an explicitly scheduled retry, and an unknown outcome. After interrupted dispatch, establish prior send closure before allowing replacement. Use the [backup and restore procedure](backup-and-restore.md) for host loss and the [manual release steps](README.md#manual-release) for release problems.
