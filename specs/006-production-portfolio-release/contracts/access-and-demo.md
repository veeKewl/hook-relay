# Access, ingestion, and public demo contract

[Phase 7 specification](../spec.md) · [Deployment contract](deployment.md)

## Ingress surfaces

| Surface | Network and credential | Allowed behavior |
| --- | --- | --- |
| Demo | Public HTTPS at `DEMO_HOST`, anonymous | Read-only static assets and dashboard deep links. Simulation writes happen in the visitor's browser. No request forwards to Rails. |
| External ingestion | Public HTTPS at distinct `INGEST_HOST`, application-key bearer auth | Exact `POST /api/v1/events` only. Existing request and response contract, `Idempotency-Key`, and application-derived scope. Unknown routes and methods are rejected before reaching Rails. |
| Real management | `https://127.0.0.1:18443` through a restricted SSH local forward and trusted private TLS, then an authorized operator session | Real dashboard, versioned management and session routes, and maintainer-only infrastructure diagnostics when separately authorized. Application keys and the interim workspace token cannot authenticate management. |
| Host administration | Explicitly authorized host operator access | Deploy, inspect infrastructure, and run maintainer account lifecycle commands. SSH identities for dashboard forwarding have no application-host shell or wider forwarding privileges. |

- Public ingress has no route to real management, operations, or health endpoints, including sign-in, API key management, dashboard test publishing, read versions, and Rails catchalls. The public demo host does not forward any method on `/api/*`; unexpected requests there return a denial rather than the SPA shell.
- Keep separate Caddy public and private listener configuration. Publish the private container listener to host `127.0.0.1:18443` only. Terminate TLS with a certificate whose SAN covers the IP literal `127.0.0.1`. Pin the private CA fingerprint through a trusted maintainer channel and trust only its public certificate in an authorized, dedicated operator browser profile or equivalent scoped trust store. Keep CA private material on the host. Certificate validation stays enabled.
- Run the tunnel from the authorized workstation as `ssh -N -o ExitOnForwardFailure=yes -L 127.0.0.1:18443:127.0.0.1:18443 <operator-ssh-user>@<approved-ssh-host>`. The SSH side restricts forwarding to that one host-loopback target and uses the approved SSH admission policy. If local port 18443 is already occupied, close the attempted forward and coordinate a separately tested operator origin before changing ports.
- Validate the expected listener, hostname, HTTP method, and exact canonical path. On the public ingest listener, any ambiguous path or method override, unexpected host, or public request for a private route fails closed. Only the proxy can reach Rails directly from the ingress network. The proxy discards untrusted forwarding and internal-classification headers and supplies trusted request context. Enforce expected production hosts and surface context in Rails as defense in depth; do not derive it from a client-controlled header.
- Public HTTP is limited to certificate validation and redirect behavior. Release rehearsals verify the route matrix before opening access. External smoke tests recheck it after opening access using the exact promoted image and proxy configuration.

Keep `GET /api/v1/health` for internal liveness. On the service-only probe path, liveness and `GET /api/v1/readiness` return only minimal status, with no dependency names, counts or tenant context. The private listener exposes detailed `GET /api/v1/readiness` only after Rails verifies a valid session and the operator’s current infrastructure maintainer grant. A valid ordinary operator session receives 403, including over the SSH tunnel. Check the grant on every detailed request. The detailed response separates admission readiness from queue and worker health and may include process availability, queue/retry age, and redacted failure counters. A queue outage leaves durable admission available when its prerequisites are healthy. Routine tenant analytics remain scoped by membership and application. Neither health route is publicly exposed.

## Named operators

Use the existing Rails stack and bcrypt for passwords, with PostgreSQL-backed identities, workspace memberships, sessions, and audit history. The deployment maintainer provisions the first operator, adds/removes memberships, disables accounts, and resets a compromised password through documented host maintenance commands. Read passwords without echo from an interactive terminal or the approved secret input channel. Exclude them from arguments, logs, audits, and shell history. Accounts, memberships, the infrastructure maintainer grant, and host tunnel credentials are independently revocable. Only deployment maintainers can set or revoke the infrastructure grant using the audited host maintenance procedure. Workspace membership grants no infrastructure access. Retain stable audit actor IDs after deactivation.

- Normalize identifiers consistently and enforce uniqueness. Reject invalid, disabled, and unknown credentials with the same safe response. Enforce bounded failed-login attempts by source and identifier with bounded storage. No public account signup, email-based password reset, or application UI for membership administration is required.
- Use an opaque random browser session secret and store only its digest server-side. Set a host-only `__Host-hookrelay_session` cookie with `Secure`, `HttpOnly`, `SameSite=Strict`, and `Path=/`. Initial limits are 30 minutes idle and eight hours absolute. Login creates a new authenticated session identifier. Logout, account revocation, and password reset invalidate the relevant sessions. Membership changes immediately apply to the next request. A workspace switch renews the session identifier and invalidates the previous one.
- Authenticate the operator and verify the live membership, then resolve application ownership or authorized workspace-wide scope at each request boundary. Treat an explicit unauthorized resource as 403 or 404 per the supported version, with no existence disclosure through lists or aggregates. Recheck authorization at replay confirmation. Existing Phase 6 work that was already durably authorized follows its documented execution eligibility.
- A single membership is selected automatically. With multiple memberships, the operator selects an authorized workspace before accessing tenant data. The session API returns only the current operator's eligible workspaces. Changing workspace or signing out clears browser query caches scoped to the previous identity/workspace before rendering another data view. Production audit records identify the actual operator for sensitive actions and label retained workspace-token-era records using their historical actor type.
- Management uses a same-origin browser session. Deny credentialed cross-origin requests and confirm origin or explicit same-origin non-browser client context for protected mutations in the private interface. Require an authenticity token bound to the active browser context for login, logout, workspace changes, and all management mutations. Use the existing JSON envelope and return no-store for auth, management, secret reveals, and credential-bearing responses. Show a recoverable sign-in state after expiration.

### Additive private session interface

| Method and path | Expected behavior |
| --- | --- |
| `GET /api/v1/operator/csrf` | From the private origin, return a short-lived authenticity token bound to a private browser context. A fresh client can obtain the token before sign-in. Responses are noncacheable. |
| `POST /api/v1/operator/session` | Accept `email` and `password` plus the bound token. Set a new session cookie and return the authenticated context. Return 401 for invalid credentials and 429 for a rate limit. |
| `GET /api/v1/operator/session` | Return current operator identity, eligible workspace references, and selected workspace reference if any. Return 401 for expired or revoked sessions. |
| `PATCH /api/v1/operator/session/workspace` | Accept `workspace_id`, verify current membership with the authenticity token, switch tenant context and renew the session. Unauthorized IDs return the same response as unavailable IDs. |
| `DELETE /api/v1/operator/session` | Verify the authenticity token, invalidate the session, and clear its cookie. A valid logout returns 204. |

Use explicit same-origin validation and token handling in the documented cURL/Ruby or TypeScript examples that register endpoints privately. Include a safe token failure and recovery flow. Maintain the existing Rails JSON and API version conventions. Where an older management filter silently returns an empty list for a foreign ID, pin the required denial in request specs and use a versioned replacement when changing a supported response contract would break a caller.

## External publishing

- Existing `Authorization: Bearer <application-key>` authentication continues on `POST /api/v1/events` at `INGEST_HOST`. Cookie, operator token, and caller-supplied application identifiers cannot select or authorize an application. Revoke old keys after rotating integrations and recheck key validity before returning any prior receipt.
- Require a valid request shape and the 256 KiB cap before admission. Apply authenticated admission budgets under concurrency and disclose retry guidance for 429. Enqueue only after durable acceptance. Distinguish stale/invalid credentials, invalid request syntax or content, conflicting key reuse, limits, and temporary unavailability with the existing versioned response conventions.
- During the 90-day protection window, an equivalent same-application repeat returns the original 202 and event ID with zero new fan-out. Preserve the v1 JSON schema after payload expiry by echoing the already verified equivalent request payload in the response and retaining the receipt metadata needed for the schema. Never repersist the expired payload or restore replay eligibility. Keep 409 for a valid key reused with different event content. Document that reuse after the guarantee can create new work. If maintaining the exact v1 response proves impossible, introduce a documented versioned contract and migration test before promoting the release.
- The public publish route is an integration API. It does not opt in to browser CORS for the demo or pass browser session state to management. Protect public API responses and logs from credential and sensitive content disclosure while retaining authorized publish receipt behavior.

## Public demo journey and state

Build a separate static demo entry from shared dashboard components and a typed simulator. The real frontend and demo build have different runtime adapters and artifact outputs. The public demo contains no live API client, endpoint key creation, operator forms, external destination form, user state, database or queue reference. It loads scripts, styles and synthetic fixtures from its own origin, with `connect-src 'none'` in the demo policy. Keep scripts, fonts, and metrics needed for the experience self-contained. Avoid unsafe-inline script, service workers that make requests, and external iframe content.

| Visitor action | Expected result |
| --- | --- |
| Open the dashboard or deep link | Known synthetic workspace with applications, endpoints, subscriptions, history, analytics, and a visible simulation banner. A stale or unknown synthetic detail link offers a way back to the demo list. |
| Publish a fixture event | One synthetic event and logical delivery enter the timeline. Show synthetic request and response details and label simulated outcomes in details, status and metrics. |
| Choose a controlled response | Default success returns simulated 200. Transient failure progresses from two simulated 503 attempts to success. An exhausted scenario uses a bounded sequence of simulated 500s and becomes eligible for one explicit simulated replay. |
| Confirm a replay | Replay retains the original logical delivery ID and previous attempts. A pending or delivered item cannot submit another replay. Show the new outcome and updated telemetry. |
| Exceed a limit or reset | Initial limits are 20 new events per browser session, three attempts in a simulated automatic cycle, and five manual replays per visitor session. Reject additional work with a brief explanation. Reset cancels pending work, removes local experience changes, and restores the fixture. |

Use deterministic scenario behavior and bounded compressed delays. Keep mutable state in the current browser tab's session storage with a schema/version marker and an expiry no later than 24 hours, falling back to in-memory state if storage is disabled or unusable. Guard timers with a reset generation so stale callbacks cannot mutate the restored fixture. Use bundled synthetic payloads, fixture identities and fake targets. The simulator is not an authority for real quotas or delivery. The public artifact itself is statically cacheable while browser simulation state is never sent to the host.

## Local validation and release evidence

1. Check both public virtual hosts and the private tunnel with distinct host/listener tests. Use a valid app key, revoked app key, no credential, valid operator session, and the old development token across the route matrix. Confirm no management data or operator sign-in is reachable over either public hostname. Check locally rehearsed origin policies and TLS certificate validation.
2. Exercise CSRF token omission, mismatch, cross-origin requests, authentication limits, session identifier renewal, next-request account and membership revocation, and tenant filtering across affected versions. Test maintainer access, denial for ordinary operators, and loss of detailed diagnostics on the next request after grant revocation. Verify minimal service probe responses contain no internal details. Verify credential, cookie and token values are absent from logs and artifacts. Confirm application-key intake and identical publish receipts through payload expiry.
3. Walk the demo in two independent browser contexts, plus an unavailable-storage scenario. Capture browser requests after assets are loaded and check for zero network API or webhook requests. Check public proxy/API/queue logs for zero demo activity. Assert that reset during a simulated retry prevents stale updates and one browser cannot affect the other's results.
4. Review the [deployment contract](deployment.md) for ports, prerequisites, live gate order, and external smoke checks. Treat authorized host access, demo and ingest DNS/TLS, production tunnel reachability, and the real receiver verification as pending until observed and recorded for the exact release.

## References

- [Rails Security Guide](https://guides.rubyonrails.org/security.html)
- [OWASP Session Management Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Session_Management_Cheat_Sheet.html)
- [Caddy listener binding](https://caddyserver.com/docs/caddyfile/directives/bind)
- [Caddy private certificate issuer](https://caddyserver.com/docs/caddyfile/directives/tls)
