# API Contract: Webhook Endpoints (additive extension)

A single additive, non-sensitive field is added to the existing
`WebhookEndpoint` object (`specs/002-webhook-endpoints/contracts/endpoints-api.md`),
on every read (list, detail, creation, rotation) — no existing field,
route, or behavior from that contract changes.

```json
{
  "id": "9c2a1e4e-....",
  "...": "every Phase 4 field, unchanged",
  "needs_secret_rotation": true
}
```

`needs_secret_rotation` is `true` when the endpoint has no usable
encrypted signing-secret value yet (`signing_secret_ciphertext IS NULL` —
data-model.md), which is always the case for every endpoint created before
this feature shipped, and `false` for any endpoint created after this
feature shipped or that has since had its secret rotated (spec FR-031;
research.md §4). The frontend Endpoints detail view (`endpoint-detail-sheet.tsx`)
surfaces this as a visible badge/banner — "Secret needs rotation before
this endpoint can receive deliveries" — rather than requiring an owner to
infer it from a delivery failure after the fact.

This field carries no information about the secret's *value* — only
whether one exists — so it introduces no new secret-exposure surface
(FR-029 is unaffected).
