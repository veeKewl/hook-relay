---
name: HookRelay
description: Restrained, data-dense developer console for webhook delivery and monitoring
colors:
  primary: "oklch(0.511 0.262 276.966)"
  primary-dark: "oklch(0.673 0.182 276.935)"
  destructive: "oklch(0.505 0.213 27.518)"
  destructive-dark: "oklch(0.704 0.191 22.216)"
  success: "oklch(0.508 0.118 165.612)"
  success-dark: "oklch(0.696 0.17 162.48)"
  warning: "oklch(0.554 0.135 66.442)"
  warning-dark: "oklch(0.769 0.188 70.08)"
  background: "oklch(1 0 0)"
  background-dark: "oklch(0.145 0 0)"
  foreground: "oklch(0.145 0 0)"
  foreground-dark: "oklch(0.95 0 0)"
  muted-foreground: "oklch(0.49 0 0)"
  border: "oklch(0.922 0 0)"
  border-dark: "oklch(1 0 0 / 10%)"
typography:
  body:
    fontFamily: "InterVariable, ui-sans-serif, system-ui, sans-serif"
    fontSize: "0.875rem"
    fontWeight: 400
    lineHeight: 1.5
  pageTitle:
    fontFamily: "InterVariable, ui-sans-serif, system-ui, sans-serif"
    fontSize: "1.5rem"
    fontWeight: 600
    letterSpacing: "-0.02em"
  sectionHeading:
    fontFamily: "InterVariable, ui-sans-serif, system-ui, sans-serif"
    fontSize: "1.125rem"
    fontWeight: 600
  mono:
    fontFamily: "JetBrains Mono, ui-monospace, SFMono-Regular, monospace"
    fontSize: "0.75rem"
rounded:
  sm: "4px"
  md: "6px"
  lg: "8px"
spacing:
  xs: "4px"
  sm: "8px"
  md: "16px"
  lg: "24px"
components:
  button-primary:
    backgroundColor: "{colors.primary}"
    textColor: "oklch(0.98 0.01 275)"
    rounded: "{rounded.md}"
    padding: "8px 16px"
  status-badge-success:
    backgroundColor: "{colors.success}"
    textColor: "{colors.success}"
    rounded: "{rounded.md}"
    padding: "2px 8px"
---

# Design System: HookRelay

## Overview

**Creative North Star: "The Instrument Panel"**

HookRelay reads like the console of a precision instrument, not a marketing
page: hairline dividers instead of boxed cards, numbers given room to be
read at a glance, and a single reserved accent color that only ever means
"this is the thing to act on." The register is Linear, Stripe, Vercel, and
Resend — restrained neutrals, one committed accent, real typographic
hierarchy instead of decoration. Nothing here is illustrated or
photographic; every visual element is either data (a chart, a table, a
JSON payload) or a control. Confirmed visual rejections: no gradients, no
decorative sparklines or progress rings, no same-size icon-plus-heading
cards as page structure, no kicker/eyebrow labels, no drop shadows as a
default elevation device.

**Key Characteristics:**
- Hairline borders are the only elevation device; nothing floats on a shadow.
- One accent color (indigo) is reserved for primary actions and live state.
- Status is always paired text + icon; color alone never carries meaning.
- Monospace is used only for identifiers, payloads, and timestamps — never as a "technical" costume.
- Dense, tabular layouts default to restraint; charts are real data, never decoration.

## Colors

Neutral ground with one committed accent, used sparingly and consistently.

### Primary
- **Signal Indigo** (`oklch(0.511 0.262 276.966)` / dark: `oklch(0.673 0.182 276.935)`): primary buttons, active navigation state, focus rings, and chart "delivered" series. Nowhere else.

### Neutral
- **Paper** (`oklch(1 0 0)`) / **Near-Black** (`oklch(0.145 0 0)`, dark mode background): page background, inverted in dark mode.
- **Ink** (`oklch(0.145 0 0)`) / **Pale Ink** (`oklch(0.95 0 0)`, dark mode): primary text.
- **Quiet Ink** (`oklch(0.49 0 0)`): secondary text, metadata, table captions.
- **Hairline** (`oklch(0.922 0 0)` light / `oklch(1 0 0 / 10%)` dark): every border, divider, and table rule in the system.

### Status
- **Delivered Green** (`oklch(0.508 0.118 165.612)` / dark: `oklch(0.696 0.17 162.48)`): successful deliveries, active endpoints, succeeded attempts.
- **Failed Red** (`oklch(0.505 0.213 27.518)` / dark: `oklch(0.704 0.191 22.216)`): failed deliveries, destructive actions.
- **Retrying Amber** (`oklch(0.554 0.135 66.442)` / dark: `oklch(0.769 0.188 70.08)`): in-flight retries, warnings.

### Named Rules
**The One Accent Rule.** Signal Indigo appears only on the primary action and the active nav item. It is never used for decoration, and a second "brand" color is never introduced.
**The Text-Plus-Icon Rule.** Every status color is paired with both an icon and a text label (e.g. "Failed" next to a red triangle). A color swatch alone never conveys delivery status.

## Typography

**Body/UI Font:** InterVariable (self-hosted variable font), with `ui-sans-serif, system-ui, sans-serif` fallback.
**Mono Font:** JetBrains Mono (self-hosted), with `ui-monospace, SFMono-Regular, monospace` fallback.

**Character:** A workhorse system-style sans for an Operate surface, paired with a mono face reserved strictly for machine-readable content (IDs, URLs, JSON, timestamps) — never used decoratively.

### Hierarchy
- **Page title** (600, 1.5rem/24px, −0.02em): one per screen, in the sticky page header.
- **Section heading** (600, 1.125rem/18px): groups of content within a page (e.g. "Delivery volume", "Event types").
- **Body** (400, 0.875rem/14px, 1.5 line-height): table cells, descriptions, form labels.
- **Caption / metadata** (400, 0.75rem/12px): timestamps, secondary table columns.
- **Mono label** (400–500, 0.75rem/12px): event types, endpoint URLs, IDs, JSON payloads.

### Named Rules
**The Working-Mono Rule.** Monospace marks something a machine will read back exactly (a URL, an ID, a payload). It is never applied to UI chrome or labels just to look "technical."

## Layout

A fixed 240px left sidebar (navigation + workspace name) and a fluid content column. Each page opens with a sticky page header (title, one-line description, and the page's single primary action pinned top-right) directly above its content — there is no separate global topbar strip. Content uses consistent horizontal padding (24px, 32px from `sm:` up) and an 8px-based vertical rhythm (space-y-3/4/6 between related groups). Tables and lists are full-bleed within their bordered container rather than padded as cards. Below `lg`, the sidebar collapses into a slide-in sheet opened from a compact mobile header; tables scroll horizontally within their own container rather than causing page-level overflow.

## Elevation & Depth

Flat by design. There is no shadow vocabulary in this system — every surface boundary is a 1px hairline border (`--border`), and grouping is expressed by a bordered container (e.g. a table, a stat row, a panel) rather than a shadow or card. Overlays (Sheet, Dialog) use a semi-transparent scrim plus a border, not a drop shadow, to separate from the page beneath.

### Named Rules
**The Flat-By-Default Rule.** No `box-shadow` appears anywhere in the resting UI. The one exception is the browser-native shadow Radix's Sheet/Dialog portal may add for stacking context, which is incidental, not a designed elevation step.

## Shapes

Corners are consistently rounded at the small end of the scale: `--radius: 0.5rem` (8px) for containers (bordered panels, dialogs, sheets, inputs), 4px (`--radius-sm`) for compact controls, and fully rounded (`rounded-full`) only for the small circular theme-toggle button. No card uses a radius larger than 8px, and no element uses a hard-edged (0px) or neobrutalist-style offset shadow.

## Components

### Buttons
- **Shape:** 6px radius (`--radius-md`), `h-9` default height.
- **Primary:** Signal Indigo background, near-white text, used for exactly one primary action per view (e.g. "Publish test event", "New application").
- **Outline / Ghost / Secondary:** transparent or neutral background with a hairline border or no border; used for every non-primary action (Replay, Edit, theme toggle, dialog cancel).

### Status badges
- **Style:** a 10%-opacity tint of the status color as background, full status color as text, paired with a small icon (`CheckCircle2`, `AlertCircle`, `Loader2` spinning, `CircleDashed`). 6px radius, compact (`px-2 py-0.5`).
- **Rule:** text color is deliberately darkened a step past the raw palette color (e.g. emerald-700 rather than emerald-500) so the badge clears 4.5:1 contrast against its own tint — never the brightest version of the status color.

### Tables
- **Style:** no card wrapper — a single hairline border around the whole table, hairline row dividers, no zebra striping. Header row is `text-xs` on `text-foreground`, body cells are `text-sm`.
- **Interactive rows:** a clickable row gets `cursor-pointer` and a neutral hover tint only — never a colored highlight.
- **Loading:** skeleton rows (pulsing muted bars), not a spinner overlay.

### Dialogs / Sheets
- **Dialog:** centered, for short, focused tasks (publish event, create application/key) — max width `max-w-md`/`max-w-lg`.
- **Sheet:** right-side drawer, for tasks that need more room or reference context behind them (endpoint form, delivery detail with its full attempt timeline). Width `sm:max-w-md` (forms) to `sm:max-w-xl` (delivery detail).

### Charts
- **Style:** Recharts area chart, each series a 2px stroke line with a soft (25%/20% opacity) gradient fill fading to transparent — never a fully opaque fill, never a decorative sparkline standing in for a real figure. Axis lines and tick marks are hidden; only a horizontal gridline and axis labels remain, both in the neutral palette.

### Navigation
- **Style:** vertical list, `text-sm font-medium`, 4px gap between items. Active item: Signal Indigo text on a 10%-opacity indigo background, no left-edge bar. Inactive: quiet-ink text, neutral hover tint.

## Do's and Don'ts

### Do:
- **Do** use the hairline border (`--border`) as the only elevation/grouping device.
- **Do** pair every status indicator with both an icon and a text label.
- **Do** reserve Signal Indigo for the one primary action and the active nav item per view.
- **Do** use JetBrains Mono only for machine-readable content (IDs, URLs, JSON, code).
- **Do** keep exactly one primary action per page header.

### Don't:
- **Don't** wrap page content in same-size icon-plus-heading-plus-text cards.
- **Don't** add a drop shadow to a resting surface; use a border instead.
- **Don't** add a kicker/eyebrow label above a heading.
- **Don't** use a decorative sparkline, progress ring, or soft-shadowed rounded rectangle in place of a real chart.
- **Don't** introduce a second accent color alongside Signal Indigo.
