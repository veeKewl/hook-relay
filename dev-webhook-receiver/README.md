# HookRelay local test receiver (development only)

A minimal, standalone HTTP server that proves HookRelay's delivery pipeline
works end to end — real signed requests, real signature verification —
without touching any real external system. See
`specs/003-event-ingestion-delivery/spec.md` User Story 8.

**Never started by a plain `docker compose up`.** It is never referenced by
a production image, and the development-only destination-safety allow-list
(`DEV_WEBHOOK_RECEIVER_HOSTS`) that lets an endpoint point at it is only
honored when `RAILS_ENV=development`.

## Start it

```bash
docker compose --profile dev up -d dev-webhook-receiver
```

Its port is published to the host (`4567`), so it is reachable both as
`dev-webhook-receiver:4567` from inside the compose network (including from
a Rails backend also running via `docker compose up`) and as
`localhost:4567` from a backend run locally outside Docker.

## Point an endpoint at it

Register a webhook endpoint (via the dashboard or the API) with
`destination_url` set to `http://dev-webhook-receiver:4567/` (or
`http://localhost:4567/`, matching whichever way your backend is running —
see `backend/.env`'s `DEV_WEBHOOK_RECEIVER_HOSTS`). This only succeeds in a
development-configured backend; the same URL is rejected everywhere else.

Copy the endpoint's signing secret from its one-time reveal (creation or
rotation response), then hand it to the receiver exactly as a real external
integrator would receive it — no container restart needed:

```bash
curl -X POST http://localhost:4567/_control/secret -d '{"secret":"whsec_..."}'
```

## Drive it

```bash
# Make the next delivery receive a 500 (or 200/400/503)
curl -X POST http://localhost:4567/_control/respond_with -d '{"status":500}'

# After HookRelay delivers, inspect what it actually sent
curl http://localhost:4567/_control/last
```

`GET /_control/last` returns the most recently captured request — headers,
body, and whether its `X-HookRelay-Signature` verified — as JSON. All state
is in-memory only; it resets when the container restarts.

Published port 4567 listens on the host loopback interface. Use an exact
development allowlist entry such as dev-webhook-receiver:4567. Captures omit
unneeded headers and record whether the timestamped v1 signature was verified.
An invalid signature receives HTTP 401.
