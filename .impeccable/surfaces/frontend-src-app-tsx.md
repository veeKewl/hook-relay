---
version: 1
slug: "frontend-src-app-tsx"
primary_target: "frontend/src/app.tsx"
related_targets: []
---

## Scope

Whole application shell and all nine navigable sections (Overview, Applications,
Endpoints, Events, Deliveries, Failed Deliveries, API Keys, Documentation,
Settings) plus the interactive webhook simulation. Mode: Operate.

## Direction contract

THESIS: Every screen proves a delivery's story at a glance — register, publish,
inspect, replay — without the eye ever hunting for it. This refuses the
generic admin-template default: same-size icon-cards scattered over a page,
a decorative sparkline standing in for real data, and chrome that competes
with the task.

OWN-WORLD: Near-white/near-black neutral ground (zinc/slate scale) with one
restrained accent (indigo) reserved for primary actions and live/success
states. Status is always text+icon, never color alone. Hairline 1px borders
are the only elevation device — no drop shadows as default chrome. Inter
(self-hosted) for UI text; JetBrains Mono (self-hosted) for identifiers,
payload bodies, and timestamps — a working use, not a costume. 8px spacing
rhythm. Persistent left sidebar + topbar app shell; no marketing chrome
anywhere.

STORY: The visitor reads HookRelay's health in under five seconds from
Overview; trusts it with production webhooks because every failure is
inspectable and replayable; registers an application, wires an endpoint,
publishes a test event, watches it deliver, and replays it on failure —
without leaving the keyboard.

FIRST VIEWPORT: Fixed left sidebar (~240px: workspace switcher, nav, nothing
else) and a topbar (page title, breadcrumb-free, primary action pinned top
right). Overview opens with a slim stat row (four compact numbers, no
icon-card chrome) directly above a real delivery-volume area chart and an
endpoint-health list, with a recent-events table anchoring the section below
the fold. The primary action is always reachable from the topbar.

FORM: seed: none (pinned) — the user's own brief names the world and its
craft bar directly, in words quotable verbatim: "Aim for the product quality
of Linear, Resend, Vercel, and Stripe. Use a restrained, modern interface
with excellent typography, thoughtful spacing, subtle borders, intuitive
navigation, and a clear information hierarchy. Avoid generic admin
templates, excessive cards, unnecessary gradients, decorative charts, and
overly large elements. Support light and dark modes." Nothing is left open
for a roll to bind; this is a pin, not a partial brief.

FINISH: unreviewed and undocumented is unfinished; this build ends with the
finish review, the verdict, DESIGN.md, and every shipping raster carrying
its provenance.
