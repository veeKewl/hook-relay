# HookRelay — Product Context

This document gives the Impeccable design skill (and any future design work)
the product context needed to make informed visual and UX decisions. It does
not prescribe a final visual identity.

## Product name

HookRelay

## Product category

Developer infrastructure — a webhook delivery and monitoring platform.

## Target audience

Software engineers and technical teams who need to publish events to, and
reliably deliver webhooks for, their own applications and customers.

## Primary purpose

Reliable webhook delivery and monitoring: give engineers confidence that
events reach subscribed endpoints, and the tools to understand and fix it
quickly when they don't.

## Primary user tasks

1. Register an application that will publish events.
2. Manage that application's destination endpoints (subscriptions).
3. Publish events through the API.
4. Inspect delivery history for an application, endpoint, or event.
5. Investigate failed deliveries (request/response detail, error reason).
6. Replay a failed delivery.

## Desired experience

Professional, precise, efficient, trustworthy, technical but approachable.
This is a tool engineers will use daily under time pressure (often while
debugging a production issue) — clarity and speed matter more than visual
flourish. It should feel akin to best-in-class developer tools (e.g.
Stripe's dashboard, GitHub, Linear) rather than a marketing site.

## Design register

Product, not marketing. Every screen should assume the visitor is already a
user trying to get something done, not a prospect being sold to.

## Accessibility requirements

- WCAG 2.1 AA as a baseline: sufficient color contrast, visible focus
  states, keyboard navigability, semantic HTML/ARIA for custom components.
- All interactive elements (including data tables and dialogs) must be
  operable via keyboard alone.
- Don't rely on color alone to convey delivery status — pair color with
  icons/text (e.g. "Failed" badge, not just a red dot).

## Responsive design requirements

The primary usage context is desktop (engineers at a workstation), but the
layout must remain usable down to tablet width for quick checks. Mobile
phone support can favor read-only/monitoring views over dense data entry.

## Light and dark mode support

Both are required from the start. Theme tokens are already defined as CSS
variables in `frontend/src/index.css` (light values on `:root`, dark values
under `.dark`) so a theme can be established without reworking component
styling later.

## Frontend framework and component stack

React 19 with TypeScript, Tailwind CSS v4, and shadcn/ui (new-york style,
Radix primitives, Lucide icons) are already scaffolded. Design work should
build on these primitives (Button, Input, Card, Table, Dialog, Sheet,
Dropdown Menu, Select, Tabs, Tooltip, Separator, Skeleton, Checkbox, Scroll
Area, Sonner) rather than introducing a parallel component library.

## Future: interactive portfolio demo

HookRelay is a public portfolio project. A future phase will add an
interactive demo mode backed by mock/seeded data so visitors can explore
the dashboard, delivery history, and failure-investigation flows without a
real backend or real webhook traffic. Keep this in mind when designing data
fetching boundaries — the UI should be able to run against either the real
API or a mock data layer.
