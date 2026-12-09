# Phase 6 Validation Quickstart

Run after Phase 6 is implemented. The new controls and endpoints described here are planned interfaces. Use a disposable development workspace, synthetic events, and a disposable signing secret. Keep the secret, workspace token, raw signatures, and event payloads out of shared evidence.

## Start the stack

From the repository root, create `.env` from `.env.example` if needed and set `DEV_WEBHOOK_RECEIVER_HOSTS=dev-webhook-receiver:4567` for the development stack. Keep the legacy raw-history switch disabled. Use the existing [Docker prerequisites](../../README.md#quick-start-docker).

```bash
docker compose build backend frontend
docker compose --profile dev build dev-webhook-receiver
docker compose up -d postgres redis
docker compose run --rm backend bin/rails db:prepare
docker compose run --rm backend bin/rails db:seed
```

Set `VITE_WORKSPACE_TOKEN` in the Compose configuration using the seeded development token. For an existing stack, stop old workers and pause publication before applying Phase 6 migrations using the [cutover design](data-model.md#indexes-and-rollout).

```bash
docker compose up -d backend sidekiq frontend
docker compose --profile dev up -d dev-webhook-receiver
curl -fsS http://localhost:3001/api/v1/health
```

Open the dashboard at `http://localhost:5173`. Create a development application supporting `task.completed`. Register an active endpoint subscribed to that event at `http://dev-webhook-receiver:4567/`. Configure the disposable secret following the [receiver setup](../../dev-webhook-receiver/README.md). In application settings set 3 attempts, 2 seconds initial delay and 10 seconds maximum delay. On the endpoint check that the effective policy is inherited.

## Run the receiver scenarios

Before each new publication, reset the receiver and apply the row's JSON to `/_control/scenario`. Publish one new test event in the dashboard and keep Events and Deliveries open to inspect the resulting attempt timeline. Wait until the case finishes before resetting receiver state.

```bash
curl -fsS -X POST http://localhost:4567/_control/reset
curl -fsS -X POST http://localhost:4567/_control/scenario \
  -H 'Content-Type: application/json' \
  --data '{"responses":[{"status":503},{"status":503},{"status":200}]}'
curl -fsS http://localhost:4567/_control/captures
```

| Scenario | Scenario JSON | Expected history and result |
| --- | --- | --- |
| Always succeeds | `{"responses":[{"status":200}]}` | Initial 200, Delivered, no retry. |
| Always fails | `{"responses":[{"status":500}]}` | Three 500 attempts, two booked retry times, Failed with attempts exhausted. Keep the ID for replay. |
| Recovers after two failures | `{"responses":[{"status":503},{"status":503},{"status":200}]}` | Initial 503, automatic 503, automatic 200, Delivered. |
| Rate limited | `{"responses":[{"status":429,"retry_after":"8"},{"status":200}]}` | Initial 429, due time eight seconds after response observation, no early retry, then 200 and Delivered. |
| Timeout | `{"responses":[{"status":200,"delay_seconds":12}]}` | Three timeout attempts without HTTP response codes, then Failed with attempts exhausted. |
| Permanent failure | `{"responses":[{"status":400}]}` | Initial 400, Failed, no retry. |
| Becomes available | Start with `{"responses":[{"status":503}]}` and switch to `{"responses":[{"status":200}]}` after observing Scheduled. | A retry succeeds with the same delivery ID. Keep the receiver reachable and change its response to simulate service recovery. Use an endpoint override with a 30-second initial delay and 60-second maximum before publishing if more time is needed. |

Compare event/delivery IDs and increasing attempt numbers with redacted captures. Confirm signature verification, status or timeout, booked retry times and final outcomes in the dashboard. Record IDs and outcomes without credentials or payloads. The receiver's configured status during a timeout is separate from the caller's observed failure.

## Replay, monitoring and interrupted dispatch

1. Set the receiver to 200. Find the always-500 record in Failed Deliveries by delivery ID. Confirm the original event and endpoint, then replay it. Verify queued feedback, one Manual replay entry numbered 4, the same logical delivery ID, Delivered status, and removal from the failure list. Overview counts one logical delivery for that event-to-endpoint pair. Repeat with a new failure and a changed endpoint URL that still reaches the controlled receiver. Check that confirmation shows the change, even if the displayed origin is unchanged.
2. Prepare two eligible terminal failures, then confirm both from the failure view. Verify individual receipts, cancellation behavior when a confirmed target becomes ineligible, event and endpoint navigation, and empty/error feedback. Use automated fault injection for mid-admission interruption and repeated confirmation.
3. Filter Overview by application, endpoint and UTC dates. Compare against the [monitoring formulas](contracts/monitoring-and-receiver.md#overview). For a small check, use four cohort deliveries: one Delivered, one terminal Failed, one Scheduled, and one replay Processing. Expected counts are four total, one successful, one failed and one pending retry, with 50% success. With valid measured responses of 40 ms, 60 ms and 200 ms, the average is 100 ms over three samples. Exercise a date range with no activity. In a disposable stack, seed both planned development-only fixtures:

   ```bash
   docker compose exec backend bin/rails hookrelay:phase6:seed_monitoring_fixture
   docker compose exec -e PHASE6_MONITORING_FIXTURE=deep backend bin/rails hookrelay:phase6:seed_monitoring_fixture
   ```

   Each fixture creates an isolated application with 10,000 terminal logical deliveries across a 90-day UTC creation window, 30,000 attempts and zero dispatch work. The deep fixture gives 9,900 deliveries one attempt each and 100 deliveries 201 attempts each, using historical replay receipts spread over time. Select each application and its representative date and endpoint filters. Verify aggregates, then record filter-to-render time for the first failure page and monitoring summary in 20 foreground requests each. At least 19 requests for each view and fixture must complete within two seconds. Save query plans for both distributions.
4. On the disposable stack prepare ten deliveries that are already Scheduled after 503 responses. Use a longer initial delay, such as 120 seconds, to give time to inspect and stop Redis. Record all booked due times. Set the receiver to 200, then run `docker compose stop redis`. Keep PostgreSQL available, restart the worker if needed, and wait until the booked times have passed. Start Redis with `docker compose start redis` and restore the worker with `docker compose up -d sidekiq`. Within two minutes of healthy processing, all ten due items should begin and arrive with their original delivery IDs. Check that no extra attempts were recorded. Use the automated race cases below for uncertain worker ownership.
5. Separately verify work committed during the outage. With PostgreSQL and the API already running, stop Redis again and publish ten new synthetic events with distinct idempotency keys to one active subscribed endpoint. Verify each publication is accepted and each initially due delivery is persisted with zero attempts while Redis is down. Keep the receiver on 200. Restore Redis and the worker, then verify all ten start within two minutes of healthy processing and each records one successful attempt. The automated recovery test also completes an in-flight failure while enqueue submission is unavailable, to prove an automatic retry can be booked during the outage.

## Run automated gates

Use the isolated PostgreSQL and Redis test configuration. Backend, from `backend/`:

```bash
RAILS_ENV=test bin/rails db:prepare
bundle exec rspec
bundle exec rubocop
bundle exec brakeman -q
bundle exec bundle-audit update
bundle exec bundle-audit check
```

Frontend, from `frontend/`:

```bash
pnpm typecheck
pnpm lint
pnpm format:check
pnpm test
pnpm exec playwright install chromium
pnpm test:e2e
pnpm audit
pnpm build
```

Mirror the [CI browser setup](../../.github/workflows/ci.yml) with a test API and no delivery worker for browser specs that need persisted data. Stub delivery progression in automated browser tests and use WebMock and deterministic resolver/transport doubles in backend tests. Use separate database connections and committed fixtures for concurrency. Automated gates use no real webhook HTTP traffic.

| Coverage | Expected evidence |
| --- | --- |
| Retry and policies | Deterministic delay, clipping, both Retry-After forms and invalid inputs, transient versus permanent classifications, disable/exhaustion, eventual 2xx, inheritance, override validation, snapshot after settings edit. |
| Dispatch and ownership | No early retries, ambiguous/lost enqueue and restarts, ten due intents committed during a queue outage, an in-flight failure that books a retry during the outage, expiry boundaries per attempt kind, stale jobs rejected by generation, no send overlap, atomic outcome/schedule, and safe late proof followed only by a fresh accepted manual confirmation. |
| Replay admission | Foreign target rejects the batch, fixed selection, stale failure or URL revision refused, rolling limits, concurrent deduplication, interrupted batch resumes unfinished items only, original results retained, no duplicate allowances. |
| Security | Unsafe target and changed endpoint blocked, no redirect bypass, current signing secret at signing, header/signature/payload redaction, timeout and body limits, negative authorization and cross-tenant tests. |
| Timeline and legacy | Pre-claim cancellation with no attempt, complete ordered history, due-time/status refresh, stable IDs, safe Phase 5 legacy behavior, v1 retirement, v2 filters and terminal stability through replay, both publication paths and publish idempotency. |
| Frontend and monitoring | Real workspace-scoped filters, matching cohort numerator/denominator and attempt samples, zero denominators/days, date bounds and cursor handling, accessible confirmation, clear refresh and error states, Playwright publish/inspect/replay and monitoring flows. |

Record regression evidence for Phase 3–5 as part of release. Perform the controlled local scenarios separately from the automated gates.

## Implementation verification — 2026-12-09

Validation used disposable PostgreSQL 17, Redis, Sidekiq, the opt-in local receiver, and Chromium.

| Check | Result |
| --- | --- |
| Controlled receiver | All seven scenarios matched the expected timeline, send count and terminal outcome. Every captured request verified the signature. The 429 retry arrived at least eight seconds after the first response. |
| Manual replay | The exhausted delivery succeeded on manual attempt four with its original delivery ID. V2 kept the original failed cycle and its three attempts. Overview still counted one logical delivery for the replayed event-to-endpoint pair. |
| Queue outage | Ten previously booked retries retained their due times. Ten additional events were accepted with pending deliveries during the outage. All twenty deliveries recovered in 16 seconds after Redis restoration. No extra attempts were recorded. |
| Migration | Migrated a fresh database, processed a pre-cutover delivery using Phase 5 rules, rolled back and reapplied the expanded schema, and verified that a rollback with Phase 6 history was blocked. |
| Monitoring | All four samples met the target in 20 of 20 filtered reads. Slowest render times were 216 ms for ordinary Overview, 96 ms for ordinary Failed Deliveries, 296 ms for deep-history Overview and 99 ms for deep-history Failed Deliveries. PostgreSQL used the failure-scope index for the list and the per-delivery attempt index for response-time aggregation. |
| Backend gates | 310 RSpec examples passed. RuboCop reported zero offenses, Brakeman reported zero warnings, and bundler-audit found no known vulnerabilities. |
| Frontend gates | 36 Vitest tests and 7 Playwright tests passed. TypeScript, ESLint, Prettier, the production build, and the dependency audit passed. The build and lint retained their existing non-failing warnings. |
