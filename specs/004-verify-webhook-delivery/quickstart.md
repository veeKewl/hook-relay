# Phase 5 Validation Quickstart

Run these checks after implementation against a disposable development stack. See the [publishing contract](contracts/events-and-deliveries-api.md), [outbound contract](contracts/outbound-webhooks.md), and [data model](data-model.md). Use synthetic payloads and disposable workspace credentials and signing secrets.

## Start the development stack

From the repository root, create `.env` from `.env.example` if needed. Follow the existing [Docker setup](../../README.md#quick-start-docker) for runtime prerequisites. For the local receiver exercise, set `DEV_WEBHOOK_RECEIVER_HOSTS=dev-webhook-receiver:4567` in the development `.env` before starting the backend and worker.

```bash
docker compose build backend frontend
docker compose up -d postgres redis
docker compose run --rm backend bin/rails db:prepare
docker compose run --rm backend bin/rails db:seed
```

Use the seed's workspace token as `VITE_WORKSPACE_TOKEN` in `.env` for Compose or `frontend/.env` for native Vite, as documented in the repository setup. Start the services and opt in to the receiver separately:

```bash
docker compose up -d backend sidekiq frontend
docker compose --profile dev up -d dev-webhook-receiver
```

Open the dashboard at `http://localhost:5173`. Create one development application with `task.completed` supported and create a disposable application API key. Register an active endpoint subscribed to `task.completed` at `http://dev-webhook-receiver:4567/`. Load the endpoint's one-time signing secret into the receiver by following the [receiver's control instructions](../../dev-webhook-receiver/README.md). Keep those credentials local.

When Docker Desktop starts an existing stack after a code update, apply any pending
migrations from the repository root. The worker refuses to start delivery work
until the schema is ready.

```bash
docker compose stop sidekiq
docker compose exec backend bin/rails db:migrate
docker compose start sidekiq
docker compose exec backend curl -fsS http://localhost:3001/api/v1/health
```

## Validate a signed local delivery

Set a shell variable `PHASE5_API_KEY` to the disposable application key. Configure the receiver for HTTP 200, then submit a synthetic event:

```bash
curl -si http://localhost:3001/api/v1/events \
  -H "Authorization: Bearer ${PHASE5_API_KEY:?Set the disposable application key}" \
  -H 'Content-Type: application/json' \
  -H 'Idempotency-Key: phase5-local-smoke-01' \
  --data '{"type":"task.completed","data":{"task_id":123,"status":"DONE"}}'
curl -fsS http://localhost:4567/_control/last
```

Expected outcomes:

1. The publisher gets HTTP 202 with one stable event ID and one matching logical delivery. Repeating the same command gives the same event and delivery IDs. Changing the payload using the same key gives HTTP 409 without another send.
2. The receiver reports a valid signature and the same event and delivery IDs. The body includes the signed event ID, type and data. Allow time for a sweep if the receiver has not yet captured the request.
3. The dashboard shows the event payload, attempt 1, Delivered, HTTP 200 and elapsed time. Leave delivery views open during a second publication to verify automatic status refresh.
4. Configure the receiver for HTTP 500 and send a fresh event using a different key. The dashboard reports Failed with the real code and one attempt. Switch it back to 200. Disable the endpoint and publish with a fresh key. The event is accepted with zero deliveries.
5. Re-enable the endpoint and repeat from the dashboard's **Publish test event** action. The same history and delivery rules apply.

For a manual queue outage check, use only a disposable Compose stack. Stop Redis with `docker compose stop redis` while PostgreSQL and the API remain available. Submit ten valid publications with distinct keys and verify 202 and persisted Pending deliveries. Restart Redis with `docker compose start redis` and restore the worker if needed with `docker compose up -d sidekiq`. All ten must reach the controlled receiver within two minutes of processing being restored. Inspect delivery history for stable IDs and no duplicate completed attempts. Use the automated recovery tests for paused-worker and uncertain-send conditions.

## Prove public delivery manually

1. Register the development Webhook.site destination supplied by the operator as an ordinary HTTPS endpoint subscribed to `task.completed`. Set the inspector to return 2xx.
2. Publish a fresh synthetic event via the API or dashboard. Leave the matching dashboard views open until completion.
3. Inspect the captured POST in the receiver. Compare the event ID in the signed body and headers and the logical delivery ID with the dashboard. Verify the signature locally using the [receiver instructions](contracts/outbound-webhooks.md#request-and-verification) and the disposable endpoint secret.
4. Record the event and delivery IDs, receiver timestamp, signature verification result and matching 2xx code. Do not include the inspector URL, raw signature, credential, or signing secret in shared evidence. Decommission the disposable test endpoint and API key after the check.

## Run automated gates

Backend from `backend/`, against the isolated test database configured by the repository:

```bash
RAILS_ENV=test bin/rails db:prepare
bundle exec rspec
bundle exec rubocop
bundle exec brakeman -q
bundle exec bundle-audit update
bundle exec bundle-audit check
```

Frontend from `frontend/`:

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

Automated acceptance includes:

| Concern | Evidence |
| --- | --- |
| Authentication, authorization and request validation | Request specs on both routes including wrong application or workspace, archive, malformed or absent data, real-size limits, catalog filtering, and auth precedence |
| Atomicity and idempotency | PostgreSQL tests with separate connections and committed fixtures for simultaneous requests, equivalent/conflicting keys, app-scoped reuse, tenant mismatch, zero subscribers and transaction rollback |
| Durable dispatch and recovery | Stub queue errors and missing jobs. Prove duplicate workers cannot send twice, pre-authorization recovery can proceed, positively closed transport can recover, uncertain authorization fails at the deadline even with blocked Redis, and a pause after the final write check never permits a replacement send or terminal state overwrite |
| Signature and outbound protection | Deterministic resolver and transport doubles, plus WebMock with real HTTP disabled. Exercise the actual receiver verifier without sockets with valid, tampered, stale, wrong-version, and wrong-secret inputs. Verify the selected peer and TLS identity, proxy disabled, redirect rejection, overall deadlines, actual 2xx/4xx/5xx, invalid response, timing, secret rotation and safe diagnostics |
| Dashboard and regressions | Vitest/RTL cover payloads, polling and status changes. A Playwright test intercepts API responses and exercises dashboard publication through final attempt display. The existing Phase 3 and 4 suites stay green |

The automated suites use no real outbound webhook traffic. Run them as soon as implementation is ready. Run the local and public smoke exercises separately and record their status as release evidence.

## Verify the history cutover

Before retiring v1, use the same authorized record to verify the original v1 history contract and the v2 safe projection. V2 responses expose `destination_origin` with no path or query and omit raw excerpts and publisher payloads. Confirm the dashboard reads v2. After cutover verify v1 delivery reads return 410 without history, v2 still exposes prior attempts, and v1 events still show the authorized publisher payload. Review the logs to confirm publisher data and HookRelay-managed credentials are absent.

## Implementation verification — 2026-12-07

| Check | Observed result |
| --- | --- |
| PostgreSQL constraints and rollout | Applied all migrations in the disposable stack. Reverted and reapplied the four reversible Phase 5 migrations in a separate database |
| Local receiver | Event acaf8421-ab11-427e-8216-b7dd0e89d96b and delivery 22abe8eb-97d6-498a-bf92-e2b14768c063 match the receiver capture. Signature verified and HTTP 200 persisted. A separate attempt recorded a real HTTP 500. Same-key publication reused the original event, and disabling the endpoint produced zero matches |
| Redis outage | Ten publications returned acceptance with pending records while Redis was stopped. All ten completed with one HTTP 200 attempt after processing resumed |
| Webhook.site and live dashboard | Event 34ac1b7b-c49c-44d2-bce4-643ebaff451e and delivery 84959008-4fa8-4a7a-b144-4186c5b27a22 match the public capture. The signature verified and the live delivery panel displayed HTTP 200 |
| Automated gates | 255 RSpec, 32 Vitest, and 7 Playwright tests passed. RuboCop, Brakeman, bundler-audit, pnpm audit, TypeScript, ESLint, Prettier, and the production build completed successfully |

The disposable publishing credentials were revoked and test endpoints disabled after capture. Existing non-failing frontend lint and bundle-size warnings remain.

### Convergence verification

All seven follow-up tasks passed. The final backend suite ran 271 examples with
zero failures. RuboCop reported no offenses, Brakeman reported no warnings, and
bundler-audit reported no vulnerabilities after the websocket-driver 0.9.2 update.
In a separate disposable database, Sidekiq refused to start on the old schema
and all three attempt-ownership migrations applied, reverted, and reapplied.
