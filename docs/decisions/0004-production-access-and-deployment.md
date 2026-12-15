# 0004 — Separate public demo, public publishing, and private management

Serve the browser-local demo as a separately built static artifact. Public publishing owns one exact application-key endpoint on its own hostname. Keep real management and session handling behind the loopback TLS listener and approved SSH forward. Detailed infrastructure status additionally requires an explicit maintainer grant.

Use a single production Compose host with project-scoped volumes, digest-pinned releases and manual promotion after rehearsal. Separating origins and routes limits public exposure and leaves the default development stack intact. The design avoids a separate production demo backend and a paid hosted identity dependency. Single-host availability depends on backup and replacement procedures. Provider eligibility and costs need live verification before approval.
