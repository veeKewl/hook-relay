# Large historical reporting rehearsal

Executed 2026-12-11 against the current working tree (not an immutable release artifact).

All four variant/view combinations passed the local threshold in development. A separate resource-capped production rehearsal is recorded below. Target-host capacity and the immutable candidate still require qualification.

## Conditions and method

- Rails 8.1.4.1 / Ruby 3.4.13 native on localhost:43502; Vite 6.4.6 on localhost:4526; Chromium through the repository-local Playwright package.
- Database: disposable Docker PostgreSQL forwarded at localhost:15437, database `hookrelay_recovery_test`. No public host, real receiver, or outbound webhook was used. No worker ran for these terminal-history fixtures.
- Existing `Deliveries::MonitoringFixture` seeded a separate synthetic workspace with two applications. Each application has 10,000 deliveries, 30,000 attempts, and two endpoints over 90 UTC calendar dates. Ordinary history has 3 attempts per delivery and no replay receipts. Deep history has 100 deliveries with 201 attempts each, 9,900 with one each, and 20,000 replay receipts.
- Actual counts were verified by Rails runner after measurement. Ordinary application ID: `8c9d9035-d269-4190-a22c-c1281c4495ac`; deep: `7f8d82ae-ead5-444b-a415-1bab93bf37c9`.
- Reused `/private/tmp/hookrelay-phase6-benchmark.cjs`, replacing frontend port 5333 with 4526, backend port 3301 with 43502, and using the isolated synthetic workspace credential. Added raw timing output; adapted driver is `/private/tmp/hookrelay-phase7-history-benchmark.cjs` (temporary local execution artifact).
- For each view and variant, 20 sequential navigations select the application and Fixture endpoint 2, set the inclusive 90-day UTC interval ending on the application creation date, then time from clicking Apply dates until the matching successful API response and result DOM appear. Timings include the local proxy, API, response parsing, and result rendering; initial page loading and filter selection are outside the measured interval.
- Application/endpoint list requests were fulfilled with previously fetched real API responses as in the Phase 6 driver. Metrics (`/api/v3/delivery_metrics`) and failed-delivery (`/api/v3/failed_deliveries`) requests were real. Each metrics response asserted 5,000 deliveries and 15,000 measured attempts, and waited for the displayed measured-attempt count. Failed-delivery responses asserted 25 rows and waited for the first matching event link.
- Runs were sequential on a developer machine with the shared test database; there was no resource cap or browser/API cache reset. Cold and warm results are retained without discards. These measurements do not establish concurrent production headroom.

## Results

| History | View | Reads within 2s | Maximum |
| --- | --- | --- | --- |
| Ordinary | Overview | 20/20 | 415 ms |
| Ordinary | Failed deliveries | 20/20 | 77 ms |
| Deep replay | Overview | 20/20 | 94 ms |
| Deep replay | Failed deliveries | 20/20 | 78 ms |

Raw readings in milliseconds, in measurement order:

```json
{"variant":"Ordinary","view":"Overview","timings":[111,115,297,187,215,209,415,293,235,178,83,81,88,88,90,89,86,87,115,87]}
{"variant":"Ordinary","view":"Failed deliveries","timings":[70,72,64,69,68,72,72,57,61,57,57,57,67,61,57,67,60,77,56,64]}
{"variant":"Deep","view":"Overview","timings":[84,91,87,90,94,85,83,83,83,84,92,92,87,93,89,87,86,87,84,87]}
{"variant":"Deep","view":"Failed deliveries","timings":[68,66,62,73,78,69,69,63,67,63,69,62,66,66,54,78,75,64,64,65]}
```

No application/query/index changes were indicated by this development-mode run. PostgreSQL migrations completed; the command subsequently exited nonzero at schema dumping because the deliberately external `SCHEMA` target was nonexistent. The verified database and successful API requests establish that the required schema was present; no repository schema dump was produced by this run.

## Resource-capped production rehearsal

On 2026-12-11, Chromium used the real private operator build and Caddy HTTPS ingress on the scoped Linux ARM64 Docker Desktop production stack. The API had 0.6 CPU and 1,280 MiB, PostgreSQL had 0.5 CPU and 2,560 MiB, and the worker had 0.7 CPU and 2,048 MiB. The browser trusted the verified loopback certificate. All application, endpoint and reporting API requests used the actual stack.

Seed with `production:benchmark:history` in the isolated benchmark project, with `HOOKRELAY_REHEARSAL=1` and a new `TOKEN_PATH` under its mounted `/rehearsal-secrets`. For each app and view, select Fixture endpoint 2. Apply the full 90-day window and time until the API result and corresponding browser content appear. Assert 5,000 deliveries and 15,000 measured samples in Overview, and 25 entries and the matching first event link in Failed deliveries.

| History | View | Rerun within 2s | Maximum | Fresh seed within 2s | Maximum |
| --- | --- | ---: | ---: | ---: | ---: |
| Ordinary | Overview | 20/20 | 97 ms | 20/20 | 143 ms |
| Ordinary | Failed deliveries | 20/20 | 62 ms | 20/20 | 68 ms |
| Deep replay | Overview | 20/20 | 88 ms | 20/20 | 117 ms |
| Deep replay | Failed deliveries | 20/20 | 55 ms | 20/20 | 63 ms |

The first run stopped after a 504 on a measured overview response. Rails recorded two cancelled PostgreSQL statements at approximately 12 seconds. The same cohort passed on rerun, and a fresh seed also passed. Slow-query sampling on the fresh run caught no active SELECT above 800 ms. The cause of the initial timeout remains unverified.

Read-only `EXPLAIN (ANALYZE, BUFFERS)` on settled ordinary fixture data used the delivery-event index for recent events (10.28 ms) and the attempt delivery-ID index for response aggregation (15.51 ms). No production query, index or timeout was changed on this evidence. Repeat from fresh data on the authorized candidate and capture query diagnostics if the timeout recurs. Timing was sequential and establishes neither peak resource headroom nor concurrent dashboard capacity.
