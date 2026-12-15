# Public demo local preparation

Observed 2026-12-11. This records local preparation, not production promotion or participant acceptance.

- Frontend TypeScript check passed.
- `./node_modules/.bin/vitest run src/lib/mock-engine/portfolio-simulator.test.ts`: five tests passed. Covers deterministic success/retry/exhaustion, preserved replay history, pending/delivered replay rejection, event/replay limits, reset generation, schema/expiry rejection and unavailable storage.
- `./node_modules/.bin/playwright test --config playwright.demo.config.ts`: two Chromium journeys passed in 7.9 seconds. Tests independent browser contexts, synthetic details/deep links, stale detail recovery, transient and exhausted responses, explicit replay, storage denial and reset during retries.
- Browser request observations after initial assets: zero non-asset requests during simulator actions. Lazy bundled same-origin fonts are explicitly allowed. API and external destination requests fail the assertion.
- Synthetic screenshots: `docs/screenshots/dashboard.png` and `docs/screenshots/delivery-detail.png`. Dashboard screenshot visually inspected locally.
- Build selection uses the Vite `@runtime-app` alias selected by `VITE_HOOKRELAY_MODE=demo`. The demo entry imports shared presentation components and the simulator without importing the real router/session/API/query client graph. Separate Docker images each use their build's `dist` output.

From `frontend`, run the isolated suite with `./node_modules/.bin/playwright test --config playwright.demo.config.ts`. Preview command: `VITE_HOOKRELAY_MODE=demo ./node_modules/.bin/vite build && ./node_modules/.bin/vite preview --host 127.0.0.1 --port 5189 --strictPort`.

## Open acceptance observations

- Exact Caddy demo CSP/API denial policy and public proxy/API/queue logs: pending release rehearsal.
- Five human participants: unobserved. Automated contexts are not participants. Record each participant's journey completion time, failures and observations before closing SC-007.
- External DNS/TLS, cloud deployment and real receiver activity: not exercised by this preparation.

A third Chromium check passed at 390 px width. It exercised keyboard navigation into the Applications fixture view, displayed the seeded subscription, and detected no horizontal overflow. Five first-time participant walkthroughs are still pending.

The [five-participant kit](demo-walkthrough.md) is ready. Human results remain unobserved.
