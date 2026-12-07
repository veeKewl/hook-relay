# API Contract: Event Type Catalog

`/api/v1/event_types` — same workspace authentication as every other
endpoint (a valid `X-Workspace-Token` is required, but the response is
identical for every workspace — this catalog is global, not tenant data;
research.md §4, §8).

## `GET /api/v1/event_types`

Return the full, system-defined event-type catalog.

**200 response**:

```json
{ "data": ["order.created", "order.updated", "order.cancelled", "payment.succeeded", "payment.failed", "invoice.paid", "customer.created", "subscription.updated"] }
```

No query params, no pagination (the catalog is small and fixed). Not
affected by any application's `supported_event_types` — this endpoint
always returns the full catalog; an application's own supported subset is
read from `GET /api/v1/applications/{id}` (`contracts/applications-api-extension.md`).
