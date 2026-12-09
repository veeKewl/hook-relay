# Contract — Failed Delivery Reads, Monitoring and Local Receiver

## Reporting scope and validation

Use the workspace authorization, success and error envelopes, and pagination from the [delivery operations contract](delivery-operations.md). Accept optional `application_id`, `webhook_endpoint_id`, `start_date` and `end_date`. Dates are UTC YYYY-MM-DD calendar days. Omit both dates for today plus the previous 13 UTC days, or specify both for an inclusive range of no more than 90 days. Use a half-open timestamp interval from start midnight through the midnight after the selected end date. Return 422 for malformed or inconsistent filters, missing date bounds, reversed dates, and an endpoint inconsistent with the authorized application filter. Unknown or foreign explicit resource IDs return the same 404. All aggregates and summaries derive from authorized application scope.

## Failed deliveries

`GET /api/v3/failed_deliveries` accepts the common filters and `event_type`, `status`, `search`, `cursor` and `limit`. Search matches an exact UUID as delivery ID or event ID, after trimming surrounding whitespace. A search UUID outside the workspace produces the same generic 404 as a nonexistent UUID. `status` may be `failed` or `replay_in_progress`. Omitting it includes both. Distinguish the groups by effective status and current replay intent. Ordinary Pending, Processing, Scheduled and Delivered work are excluded.

Filter and order by the last terminal failure time, including during replay. Use descending failure time and ID keyset pagination, with the cursor bound to the normalized filters. Return summary rows with safe last failure, attempt count, and resource links derivable from entity IDs. Keep a successful replay in history and remove it from the failure collection on refresh.

## Overview

| Route | Response |
| --- | --- |
| `GET /api/v3/delivery_metrics` | `data` contains the effective `start_date` and `end_date`, `totals`, `daily`, and `recent_events`. |
| `GET /api/v3/delivery_metrics/endpoints` | Same date and scope filters, plus `cursor` and `limit`. Return endpoint summaries keyed by stable application and endpoint IDs, ordered by endpoint ID for deterministic keyset reads. |

`totals` and each endpoint summary expose `total_deliveries`, `successful_deliveries`, `failed_deliveries`, `pending_retries`, `success_rate_percent`, `average_response_time_ms` and `response_sample_count`. Counts are nonnegative integers. Return numeric rate and average or null when their denominator is zero. Round for display in the frontend. Show the measured-attempt sample count and label the response-time measure as attempt-based. Durations are persisted sender measurements, including transport setup, when a valid HTTP response was recorded.

`daily` is ascending by UTC date and contains `date`, `total_deliveries`, and `failed_deliveries` with zero buckets for dates without matching deliveries. Counts use original delivery creation and current effective status. A scheduled, overdue automatic retry contributes to pending retries. An active manual replay is excluded from resolved delivery counts, while its completed response samples count if measured. Replays change current outcomes without creating another logical delivery. Endpoint rows include name and current endpoint status for display and include historical activity for archived endpoints.

`recent_events` is at most ten event summaries ordered by acceptance time and ID descending. Include event and application ID, event type and acceptance time. Scope by event acceptance within the same date filters. With an endpoint filter, use existence of an associated logical delivery. Include zero-delivery events when unfiltered by endpoint. Provide authorized navigation to event detail for payload inspection. Never include payloads in the metrics response.

Use filtered database aggregates over one row per logical delivery, then compute measured attempt sum and count separately. Use a single statement or one short consistent read snapshot per response. Page endpoint breakdown separately. Keep date ranges, page sizes, and recent activity bounded. Verify the indexed approach against both representative fixtures in the [validation quickstart](../quickstart.md#replay-monitoring-and-interrupted-dispatch), including deep histories. If the indexed approach misses SC-005, use per-delivery measured sums and counts updated atomically with finalized attempts to preserve cohort semantics without reading each attempt in the reporting path. The frontend reuses Recharts and displays unavailable, empty, loading, and error states distinctly.

## Local development receiver

Extend the opt-in receiver. Preserve signature verification, the exact development allowlist, the loopback-bound control port, and existing Phase 5 control endpoints.

| Control | Request and effect |
| --- | --- |
| `POST /_control/reset` | Reset response behavior to 200 and clear captures. Retain the disposable signing secret. |
| `POST /_control/scenario` | Accept `{ "responses": [{"status": 503}, {"status": 200}] }`. A sequence has 1–10 entries and repeats its last entry when exhausted. Each entry accepts a 200–599 integer status, optional `retry_after` string, and optional integer `delay_seconds` from 0 through 15. Reject invalid input before replacing the scenario. |
| `GET /_control/captures` | Return up to the latest 100 receipt records in arrival order. Include event ID, logical delivery ID, attempt number, received time, signature verification boolean and selected response status. Omit body, secret, signature and raw headers. |

Keep scenario state in receiver memory and select a step atomically as a verified webhook arrives. Sleep or emit the response outside the state lock. An invalid signature returns 401 and does not advance the scenario. Captures record the selected response before any simulated response delay. A delayed capture does not imply HookRelay received a response. Reject control header values with unsafe control characters. The development receiver is exercised manually on disposable local infrastructure. Automated release verification stubs outbound delivery, even when testing receiver behavior or queue recovery.
