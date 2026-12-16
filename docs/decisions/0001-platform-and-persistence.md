# 0001 — Keep the modular monolith and PostgreSQL

Use the existing Rails API and React product as one deployable application with separate web and worker processes. PostgreSQL owns tenant state and durable delivery intent. Redis provides notifications to Sidekiq. This keeps the transactional boundary around event acceptance and delivery fan-out and makes an empty queue recoverable. Separate application services would add network and consistency boundaries to the same workflow.

## Consequences

Review application scope at every resource boundary. Budget connections across API, worker, maintenance and recovery. Rehearse populated migrations and restore logical backups against the same PostgreSQL major version.
