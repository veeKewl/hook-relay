# Production route and credential boundaries

Source of truth for individual paths and methods is [Rails routes](../../backend/config/routes.rb). Application ingress exposes exact POST /api/v1/events, matched on the publishing hostname. The demo hostname serves static artifacts only. Private operator ingress is separate from both public origins.

| Surface | Principal and checks | Sensitive effects |
| --- | --- | --- |
| Private operator sign-in, session and workspace selection | Trusted private listener, bound authenticity token on mutations, active account and session, current workspace membership on workspace selection | Named, audited account access and revocation. No real workspace-wide build credentials. |
| V1 application, endpoint, subscription and event-type management | Current named operator and workspace/application ownership. Use V4 endpoints and events lists for filtered reads. | Application lifecycle, endpoint editing/archive, subscriptions, signing secret rotation and dashboard test publish. |
| V1 key management | Current named operator with scope over the owning application | Issue and reveal once, revoke, and attribute credential administration. |
| V1 machine event ingestion | Valid application bearer key for an active application, application-scoped admission and idempotency | Durable event and fan-out admission. No management privileges. |
| V1–V4 event/delivery history and analytics where routed | Current named operator with resource scope on private ingress | Protect endpoint/event IDs, filters, historical detail and aggregate. Keep old projection meanings and retire incompatible filters explicitly. |
| V3 replay preview, admission and history | Current operator and workspace scope, validated receipt/selection, destination and ownership checks | Protect confirmation and old attempt history. Attribute admitted work and apply configured limits. |
| Operational readiness | Minimal internal service probe, or current operator session plus explicit infrastructure maintainer grant on the private listener | Detailed queue, worker, database and counters available to maintainers only. |
| Worker | Durable application-owned delivery intent and unique send ownership | Initial, retry, recovery and manual replay use the shared safe request client. All verify destination policy, connected peer and TLS, with bounded time and signing on exact bytes. |

Production rejects filtered V1 endpoint and event lists with 410 and names the replacement V4 route. Filtered V2 delivery history requests use V3. Unfiltered and unaffected route semantics are preserved. V4 filtered lists and V3 history return 404 for explicit foreign or unknown resource IDs. V1 machine publishing remains separate from dashboard test publishing.

The production verification matrix includes no credential, revoked credentials, a valid foreign principal, a valid ordinary operator, a valid infrastructure maintainer, an application key, and the interim development token. Test protected operations through their normal route and the public boundary. Record findings and evidence without raw credential values, destination URLs or payloads.
