# 0002 — Durable dispatch with bounded at-least-once delivery

Commit event, matching fan-out and acceptance receipt before acknowledging. Sidekiq sends asynchronously. The database sweeper rediscovers due work after lost queue notifications. Claims and ownership checks prevent concurrent sends of a logical delivery. Preserve attempt and receipt history through retry or replay.

A receiver can accept a request before HookRelay records the response. Record ambiguity explicitly and treat stable delivery IDs as consumer deduplication keys. Queue-only persistence and exactly-once claims would obscure these failure modes. During restore, reconcile post-snapshot sends before authorizing resumption.
