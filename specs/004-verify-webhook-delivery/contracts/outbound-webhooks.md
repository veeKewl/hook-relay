# Contract — Outbound Webhooks

This contract extends the [003 outbound contract](../../003-event-ingestion-delivery/contracts/webhook-delivery-contract.md).

## Request and verification

HookRelay sends one HTTP POST per authorized attempt to the stored destination URL. The server uses HTTPS for public production destinations. It does not follow redirects.

```http
Content-Type: application/json
X-HookRelay-Event-Id: <event UUID>
X-HookRelay-Delivery-Id: <logical delivery UUID>
X-HookRelay-Attempt: 1
X-HookRelay-Event-Type: task.completed
X-HookRelay-Timestamp: <Unix seconds>
X-HookRelay-Signature-Version: v1
X-HookRelay-Signature: <64 lowercase hexadecimal digits>
```

```json
{
  "event_id": "<same event UUID as the header>",
  "type": "task.completed",
  "data": { "task_id": 123, "status": "DONE" }
}
```

JSON whitespace and object property order are examples. Verify the exact bytes received. Preserve the existing `v1` algorithm and header names. Compute the hex HMAC-SHA256 with the active endpoint signing secret over the timestamp header bytes, a literal period, and the untouched request body bytes. The secret is selected at signing time even if the delivery was created before a rotation. Legacy destinations that require rotation cannot send until they have a usable secret.

Receiver verification steps:

1. Require version `v1`, a decimal timestamp and a well-formed 64-character hexadecimal signature.
2. Reject timestamps outside a five-minute window in either direction. Check the body MAC with a constant-time comparison before parsing or processing the JSON.
3. Process each logical delivery at most once on the receiver side using its stable delivery ID scoped to the endpoint. The timestamp and body are authenticated by the MAC. The delivery and attempt headers are transport metadata. When deduplication identity itself must be authenticated, use the signed event ID scoped to the receiving endpoint.
4. Use the current secret after rotation and keep secrets and received identifiers out of shared troubleshooting evidence when unnecessary.

## Outcomes and delivery guarantees

| Observation | Logical result |
| --- | --- |
| Valid final 2xx status and headers | Delivered, with actual status and duration |
| Valid final 3xx status and headers | Failed with `redirect_not_followed`. No request to the redirect target |
| Other valid final non-2xx status | Failed with `http_error` and actual status |
| DNS, TLS, connection, timeout or protocol failure | Failed with the corresponding safe category. Include a parsed valid status if independently observed |
| Destination disallowed or signing secret unavailable | Failed before POST with `unsafe_destination` or `secret_needs_rotation` |
| Worker interrupted and result unavailable | Interrupted attempt with unknown external outcome. The [recovery rules](../data-model.md#state-and-ownership) govern any second attempt |

Queue execution is at least once. A completed ordinary failure is terminal. An interrupted initial attempt permits at most one additional send with the same logical delivery ID, after the prior sender is proven unable to send. If HookRelay cannot confirm that by the recovery deadline, it reports Failed with an unknown external outcome and authorizes no replacement. The original authorized write may already have reached the receiver or may still complete if its worker paused after the final write check. There is no exactly-once HTTP guarantee.
