# Phase 7 isolated load results

Run date in the developer timezone: 2026-12-10. Checkout included uncommitted Phase 7 changes, so this output is rehearsal evidence and is not a promotion record for an immutable revision. Apple Silicon Docker Desktop ran Linux ARM64 images in the dedicated `hookrelay-phase7-benchmark` project. The Compose service caps came from the production configuration. The HTTPS receiver used only an internal Compose network with no external worker egress. Two active subscriptions were present for every event. Certificate and webhook signature verification were enabled.

| Profile | Accepted | Elapsed | API p50 | API p95 | API p99 |
| --- | ---: | ---: | ---: | ---: | ---: |
| Smoke, 2/s for 5 seconds | 10/10 | 4.55 s | 45.60 ms | 280.81 ms | 280.81 ms |
| Near the body ceiling, 250 KiB fixture data | 10/10 | 4.53 s | 34.07 ms | 141.71 ms | 141.71 ms |
| 5/s for 570 s, 10/s for 30 s, then 5/s for 30 s | 3,300/3,300 | 629.54 s | 30.75 ms | 41.01 ms | 45.61 ms |

All 6,640 deliveries reached Delivered before the final count, and the isolated receiver verified all 6,640 timestamped signatures. The p95 from durable acceptance to first attempt was 4.85 s, and all 6,640 initial attempts started within 10 s. The combined run ended with no delivery backlog. The steady profile delivered 5.24 accepted events/s including the burst. These results are for the capped local stack. OCI host-level sizing, live ingress, ARM target boot, and independently staged workload resource headroom have separate gates.

The exact production-shaped workload commands use `production/compose.benchmark.yaml`, `production:benchmark:prepare` and `production/bin/benchmark`. Long-history dashboard timings, per-service resource sampling, and target-host repeatability require their own evidence.

After load, idle container observations were API 143 MiB of 1.25 GiB, Sidekiq 152 MiB of 2 GiB, PostgreSQL 84 MiB of 2.5 GiB, and Redis 11 MiB of 768 MiB. These idle samples do not establish peak resource headroom. The [historical reporting browser runs](historical-reporting.md) include two complete passes with production resource caps, each with 80 reads under two seconds. An initial proxy timeout remains in the record. Peak sampling under a combined workload and repetition on the chosen host remain open.

## Sampled repeat on 2026-12-11 UTC

The same capped stack ran the steady publish profile with the historical cohorts present and sampled its eight isolated containers and PostgreSQL 54 times. The client measured 629.55 monotonic seconds. PostgreSQL timestamps spanned more than three hours with multiple gaps of about 15 minutes between samples. This run documents a missed gate. It cannot qualify steady-load capacity or establish the cause of individual timeouts. Repeat on a stable Linux host and compare wall and monotonic elapsed time before using results for qualification.

| Check | Observation |
| --- | --- |
| Publish results | 3,297 HTTP 202 responses, two HTTP 503s and one transport error out of 3,300 attempts. Acceptance p50 34.42 ms, p95 1,231.06 ms, p99 2,632.79 ms. |
| Durable deliveries | 6,596 records, of which 6,592 delivered. Two failures were interrupted before any send and two retained an unknown outcome after send authorization. |
| Initial attempt start | p50 3.47 s, p95 924.69 s, p99 930.38 s. 5,944 of 6,596 started within 10 s. The wall-clock gaps prevent a meaningful drain time. |
| Sampled maxima | 12 PostgreSQL connections, four concurrently processing deliveries, 232 pending or scheduled, 156,268,211 database bytes. |
| Sampled CPU and memory | API 30.85% of a CPU core and 14.59% of memory cap, worker 74.79% and 9.37%, PostgreSQL 41.89% and 8.25%, Redis 2.41% and 1.48%. Values are observed samples. |
| Disk and backup | The shared rehearsal filesystem reported 84% allocated. It does not represent the dedicated 50 GB OCI volume or confirm backup retention capacity. |

The read-only dispatch plan used the status/recent-attempt index and completed in 1.09 ms with no due rows. The retention eligibility plan selected 200 payload candidates in 8.06 ms and used the event date index. It scanned 40,000 completed replay items for outstanding work. These measurements and the [historical reporting plans](historical-reporting.md) do not justify a schema change. Recheck retention against representative outstanding replay volume during target sizing.
