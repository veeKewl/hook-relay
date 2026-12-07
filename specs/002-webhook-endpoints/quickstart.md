# Quickstart: Webhook Endpoints & Event Subscriptions

Validation guide for this feature once implemented. Assumes the same local
setup as `specs/001-application-management/quickstart.md` (backend + frontend
running, a seeded workspace token available as `$WORKSPACE_TOKEN`).

## Prerequisites

- Backend running with this feature's new migrations applied
  (`bin/rails db:migrate`): `webhook_endpoints`, `event_subscriptions`, and
  the `supported_event_types` column on `applications`.
- At least one existing application in the workspace (from Phase 3) — grab
  its id as `$APPLICATION_ID`.

## 1. Confirm the new catalog endpoint works and is authenticated

```bash
curl -i http://localhost:3000/api/v1/event_types
# Expect: 401, { "error": { "code": "unauthenticated", ... } }

curl http://localhost:3000/api/v1/event_types -H "X-Workspace-Token: $WORKSPACE_TOKEN"
# Expect: 200, { "data": ["order.created", ... 8 total] }
```

Validates FR-012, FR-025.

## 2. Register an endpoint with an initial subscription

```bash
curl -i -X POST http://localhost:3000/api/v1/endpoints \
  -H "X-Workspace-Token: $WORKSPACE_TOKEN" -H "Content-Type: application/json" \
  -d "{\"application_id\":\"$APPLICATION_ID\",\"name\":\"Primary Webhook\",\"destination_url\":\"https://example.com/hooks/hookrelay\",\"event_types\":[\"order.created\"]}"
# Expect: 201, WebhookEndpoint object including a one-time "signing_secret"
```

Save the returned `id` as `$ENDPOINT_ID` and note the `signing_secret` value
shown — it is never shown again (FR-008, FR-009).

```bash
curl http://localhost:3000/api/v1/endpoints/$ENDPOINT_ID -H "X-Workspace-Token: $WORKSPACE_TOKEN"
# Expect: 200, same object but WITHOUT "signing_secret" (only signing_secret_prefix)
```

Validates FR-001, FR-005, FR-008, FR-009, SC-001.

## 3. Destination URL safety rejection

```bash
curl -i -X POST http://localhost:3000/api/v1/endpoints \
  -H "X-Workspace-Token: $WORKSPACE_TOKEN" -H "Content-Type: application/json" \
  -d "{\"application_id\":\"$APPLICATION_ID\",\"name\":\"Bad\",\"destination_url\":\"http://169.254.169.254/latest/meta-data\"}"
# Expect: 422 validation_failed

curl -i -X POST http://localhost:3000/api/v1/endpoints \
  -H "X-Workspace-Token: $WORKSPACE_TOKEN" -H "Content-Type: application/json" \
  -d "{\"application_id\":\"$APPLICATION_ID\",\"name\":\"Bad\",\"destination_url\":\"https://localhost:3000/hook\"}"
# Expect: 422 validation_failed
```

Validates FR-003, SC-003.

## 4. Manage event subscriptions

```bash
curl -i -X POST http://localhost:3000/api/v1/endpoints/$ENDPOINT_ID/event_subscriptions \
  -H "X-Workspace-Token: $WORKSPACE_TOKEN" -H "Content-Type: application/json" \
  -d '{"event_type":"order.updated"}'
# Expect: 201

# Duplicate
curl -i -X POST http://localhost:3000/api/v1/endpoints/$ENDPOINT_ID/event_subscriptions \
  -H "X-Workspace-Token: $WORKSPACE_TOKEN" -H "Content-Type: application/json" \
  -d '{"event_type":"order.updated"}'
# Expect: 200, error.code "already_subscribed"

# Remove (use the subscription's own id from the create response)
curl -i -X DELETE http://localhost:3000/api/v1/endpoints/$ENDPOINT_ID/event_subscriptions/<subscription-id> \
  -H "X-Workspace-Token: $WORKSPACE_TOKEN"
# Expect: 200
```

Validates FR-012–FR-016, SC-006.

## 5. Restrict an application's supported event types, then re-check subscription rejection

```bash
curl -i -X PATCH http://localhost:3000/api/v1/applications/$APPLICATION_ID \
  -H "X-Workspace-Token: $WORKSPACE_TOKEN" -H "Content-Type: application/json" \
  -d '{"supported_event_types": ["order.created"]}'
# Expect: 200

curl -i -X POST http://localhost:3000/api/v1/endpoints/$ENDPOINT_ID/event_subscriptions \
  -H "X-Workspace-Token: $WORKSPACE_TOKEN" -H "Content-Type: application/json" \
  -d '{"event_type":"payment.succeeded"}'
# Expect: 422 validation_failed (payment.succeeded no longer supported by this application)
```

Validates FR-013, FR-014, User Story 5.

## 6. List, search, and filter endpoints

```bash
curl http://localhost:3000/api/v1/endpoints -H "X-Workspace-Token: $WORKSPACE_TOKEN"
curl "http://localhost:3000/api/v1/endpoints?q=primary" -H "X-Workspace-Token: $WORKSPACE_TOKEN"
curl "http://localhost:3000/api/v1/endpoints?application_id=$APPLICATION_ID" -H "X-Workspace-Token: $WORKSPACE_TOKEN"
curl "http://localhost:3000/api/v1/endpoints?status=disabled" -H "X-Workspace-Token: $WORKSPACE_TOKEN"
```

Validates FR-017–FR-019, FR-026, SC-002.

## 7. Status transitions, edit-while-inactive, and secret rotation

```bash
# Archive directly from active (no intermediate "disabled" step required)
curl -i -X PATCH http://localhost:3000/api/v1/endpoints/$ENDPOINT_ID \
  -H "X-Workspace-Token: $WORKSPACE_TOKEN" -H "Content-Type: application/json" \
  -d '{"status":"archived"}'

# Still fully editable while archived
curl -i -X PATCH http://localhost:3000/api/v1/endpoints/$ENDPOINT_ID \
  -H "X-Workspace-Token: $WORKSPACE_TOKEN" -H "Content-Type: application/json" \
  -d '{"description":"Updated while archived"}'
# Expect: 200 (not rejected)

# Secret rotation while archived
curl -i -X POST http://localhost:3000/api/v1/endpoints/$ENDPOINT_ID/rotate_secret \
  -H "X-Workspace-Token: $WORKSPACE_TOKEN"
# Expect: 200, a new one-time "signing_secret", previous secret now invalid

# Restore directly back to active
curl -i -X PATCH http://localhost:3000/api/v1/endpoints/$ENDPOINT_ID \
  -H "X-Workspace-Token: $WORKSPACE_TOKEN" -H "Content-Type: application/json" \
  -d '{"status":"active"}'
```

Validates FR-010, FR-021–FR-023, the Clarifications section's two resolved
questions, SC-004.

## 8. Cross-workspace isolation

```bash
curl http://localhost:3000/api/v1/endpoints/$ENDPOINT_ID -H "X-Workspace-Token: $WORKSPACE_B_TOKEN"
# Expect: 404, identical in shape to a truly nonexistent id
```

Validates FR-007, FR-025, SC-005.

## 9. Durability

```bash
docker compose restart backend postgres
curl http://localhost:3000/api/v1/endpoints/$ENDPOINT_ID -H "X-Workspace-Token: $WORKSPACE_TOKEN"
# Expect: endpoint, its subscriptions, and its secret_rotated_at all present and unchanged
```

Validates SC-007.

## 10. Frontend, end to end

1. Open `/endpoints` — confirm the list loads from the real backend
   (Network tab shows `GET /api/v1/endpoints`, not a localStorage read).
2. Create an endpoint (picking an application and event types from its
   supported set), search/filter, open its detail view, reveal its secret
   once, edit it, disable it, archive it, rotate its secret (with the
   confirmation dialog), and restore it — confirming each matches §2–7
   above through the UI.
3. Open an application's own detail view — confirm its endpoints are listed
   and its "Supported event types" section is editable (FR-026, User
   Story 5).
4. Open `/events`, `/deliveries`, `/failed-deliveries`, `/api-keys` —
   confirm they still work exactly as before, against the existing mock
   data (FR-027; unaffected by this feature).

## Automated test entry points (FR-029)

- `backend/spec/requests/api/v1/endpoints_spec.rb`,
  `event_subscriptions_spec.rb`, `event_types_spec.rb` — exercise every
  scenario above.
- `backend/spec/models/webhook_endpoint_spec.rb`,
  `event_subscription_spec.rb` — validation, URL-safety, and secret-handling
  unit coverage; `application_spec.rb` extended for `supported_event_types`.
- `frontend/src/features/endpoints/*.test.tsx` — component/hook coverage
  against a mocked real API client (not the mock engine).
- `frontend/e2e/webhook-endpoints.spec.ts` — the full register → subscribe →
  search → edit → disable/archive → rotate-secret → restore journey, plus
  the application-level supported-event-types edit flow, through the real
  backend.
