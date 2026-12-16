# Production runtime and lifecycle rehearsal

The isolated local ARM64 stack booted PostgreSQL, Redis, Caddy, Rails, Sidekiq and both static images from the production Compose configuration. Rails migrations ran explicitly before API and worker startup on an empty target and against the disposable Phase 6 schema. The checked-in SQL structure was regenerated from the migrated PostgreSQL database. The normal development Compose file and Makefile were unchanged.

The loopback-only operator listener served a production session over trusted rehearsal TLS with an allowed host and the expected proxy context. A missing runtime key kept an intentionally invalid candidate unhealthy. With public routes gated, the rehearsal replaced the rejected image with a separately saved compatible local image, confirmed the original image identity, and verified API liveness. PostgreSQL and Redis remained in place. This exercises the compatible local rollback path. The distinct earlier rehearsal also refused to pull an unavailable rollback image. A real predecessor and its migration compatibility require an immutable release record.

The frontend responds to missing or expired private sessions without showing tenant data. Its browser tests use deterministic fixtures. The separately built demo asset scan found no live API references or development workspace-token header.
