# Contract — Application and Endpoint Retry Policies

These are additive, workspace-authorized v1 routes. Existing create/edit endpoints and publish credentials retain their contracts.

| Route | Result |
| --- | --- |
| `GET /api/v1/applications/:application_id/retry_policy` | Return `data.policy` containing the current application default. |
| `PUT /api/v1/applications/:application_id/retry_policy` | Require `{ "policy": <Policy> }`, then replace the application default and return `data.policy`. |
| `GET /api/v1/endpoints/:endpoint_id/retry_policy` | Return the effective endpoint configuration described below. |
| `PUT /api/v1/endpoints/:endpoint_id/retry_policy` | Require `{ "override": <Policy or null> }`. Replace the complete override or remove it, then return effective endpoint configuration. |

`Policy` consists of boolean `enabled`, integer `max_attempts` from 1 through 10 including the initial attempt, integer `initial_delay_seconds`, and integer `max_delay_seconds`, with `1 ≤ initial_delay_seconds ≤ max_delay_seconds ≤ 86400`. The default is `{ "enabled": true, "max_attempts": 5, "initial_delay_seconds": 30, "max_delay_seconds": 1800 }`. Send all four fields. Reject missing fields and invalid types or ranges with 422 and field-specific details, preserving prior values. `null` is allowed only for the complete endpoint override. Reject malformed JSON with 400. Unauthorized workspace access and missing/foreign target IDs follow the shared [operations contract](delivery-operations.md).

Endpoint responses have `data.override` (null or Policy), `data.effective_policy` (Policy), and `data.source` (`application` or `endpoint`). The interface uses the returned effective values as authoritative and displays where they came from. The settings copy explains that changes apply to newly created logical deliveries. A queued retry keeps its booked time and a replay remains a single attempt. A disabled policy still allows the initial attempt.
