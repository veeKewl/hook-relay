# Quickstart: Application Management

Validation guide for this feature once implemented. Assumes the local
Docker Compose stack (`make dev`) or the native `bin/rails server` +
`pnpm dev` setup from the root `README.md`.

## Prerequisites

- Backend running with the new `workspaces`/`applications` migrations
  applied (`bin/rails db:migrate`).
- A seeded workspace and its `api_token` (see `db/seeds.rb`, extended by
  this feature to print one on first run for local testing).
- Frontend running against the backend (`VITE_API_PROXY_TARGET` pointed at
  the Rails server, as already configured).

## 1. Confirm the endpoint is not publicly reachable unauthenticated

```bash
curl -i http://localhost:3000/api/v1/applications
# Expect: 401, { "error": { "code": "unauthenticated", ... } }
```

Validates FR-015.

## 2. Create an application

```bash
curl -i -X POST http://localhost:3000/api/v1/applications \
  -H "X-Workspace-Token: $WORKSPACE_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"name":"Storefront","description":"Primary storefront","environment":"production"}'
# Expect: 201, Application object with status "active"
```

Repeat with the same name and workspace token — expect `422
validation_failed` (FR-002, User Story 1 scenario 2).

## 3. List, search, and filter

```bash
curl http://localhost:3000/api/v1/applications -H "X-Workspace-Token: $WORKSPACE_TOKEN"
curl "http://localhost:3000/api/v1/applications?q=store" -H "X-Workspace-Token: $WORKSPACE_TOKEN"
curl "http://localhost:3000/api/v1/applications?status=archived" -H "X-Workspace-Token: $WORKSPACE_TOKEN"
```

Validates FR-005, FR-006. Create 30+ applications and follow
`meta.next_cursor` across two calls to validate FR-006a's incremental
loading.

## 4. Cross-workspace isolation

```bash
curl http://localhost:3000/api/v1/applications/<id-from-workspace-A> \
  -H "X-Workspace-Token: $WORKSPACE_B_TOKEN"
# Expect: 404, identical in shape to a request for a truly nonexistent id
```

Validates FR-008, FR-016, SC-004.

## 5. Edit, archive, restore

```bash
# Edit
curl -i -X PATCH http://localhost:3000/api/v1/applications/<id> \
  -H "X-Workspace-Token: $WORKSPACE_TOKEN" -H "Content-Type: application/json" \
  -d '{"description":"Updated description"}'

# Archive
curl -i -X POST http://localhost:3000/api/v1/applications/<id>/archive \
  -H "X-Workspace-Token: $WORKSPACE_TOKEN"

# Edit while archived — expect 422
curl -i -X PATCH http://localhost:3000/api/v1/applications/<id> \
  -H "X-Workspace-Token: $WORKSPACE_TOKEN" -H "Content-Type: application/json" \
  -d '{"description":"Should be rejected"}'

# Restore
curl -i -X POST http://localhost:3000/api/v1/applications/<id>/restore \
  -H "X-Workspace-Token: $WORKSPACE_TOKEN"
```

Validates FR-009–FR-013.

## 6. Durability

```bash
docker compose restart backend postgres
curl http://localhost:3000/api/v1/applications -H "X-Workspace-Token: $WORKSPACE_TOKEN"
# Expect: every previously created/archived application still present, unchanged
```

Validates FR-014, SC-006.

## 7. Frontend, end to end

1. Open `/applications` — confirm the list loads from the real backend
   (Network tab shows `GET /api/v1/applications`, not a localStorage read).
2. Create, search, open details, edit, archive, and restore an application
   through the UI, confirming each matches §2–5 above.
3. Open `/endpoints`, `/events`, `/deliveries`, `/failed-deliveries`,
   `/api-keys` — confirm they still work exactly as before, against the
   existing mock data (FR-017; unaffected by this feature).

## Automated test entry points (FR-018)

- `backend/spec/requests/api/v1/applications_spec.rb` — exercises every
  scenario above.
- `backend/spec/models/application_spec.rb` — validation and state-machine
  unit coverage.
- `frontend/src/features/applications/*.test.tsx` — component/hook coverage
  against a mocked real API client (not the mock engine).
- `frontend/e2e/application-management.spec.ts` — the full create → search →
  view → edit → archive → restore journey through the real backend.
