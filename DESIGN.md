# QuotaBar — Design System (Impeccable Operate Mode)

## Aesthetic Direction: Precision Telemetry Ledger
A quiet, instrument-grade native macOS utility built for 2-second glances. The interface disappears into the task: crisp typographic hierarchy, tabular numerals, hairline elevation, and one functional signature move.

## Signature Move: Window Pace Tick
Every horizontal usage bar renders a razor-thin vertical tick mark (`1.5pt`) at the exact elapsed percentage of the rolling window (`(now - windowStart) / windowDuration`).
- Fill behind the tick: spending under pace (sustainable).
- Fill ahead of the tick: burning faster than the window refreshes.
- Hovering any window row surfaces the exact pace delta inline.

## Menu Bar Micro-Gauge
The `NSStatusItem` renders crisp vector micro-bars (one slim vertical column per account) directly in the macOS menu bar so all accounts are legible at zero clicks, with semantic tinting only when an account reaches caution/critical/exhausted thresholds.

## Typography
Single family: **SF Pro** (`Font.system`), fixed role scale, `.monospacedDigit()` on every numeric value.
- **App Title:** `13pt Semibold`
- **Account Name:** `13pt Semibold`, primary foreground
- **Account Meta (email · plan):** `11pt Regular`, secondary foreground, single-line middle/tail truncation
- **Window Label:** `11pt Medium`, primary/secondary foreground
- **Metric Percentage:** `12pt Semibold`, `.monospacedDigit()`
- **Reset / Pace Meta:** `11pt Regular`, `.monospacedDigit()`, secondary foreground

## Color Roles (Adaptive Dark & Light)
- **Canvas:** Dark `#131417` / Light `#F5F5F7`
- **Elevated Row / Card:** Dark `#1B1D22` / Light `#FFFFFF`
- **Hairline Border (declared once):** Dark `white @ 8%` / Light `black @ 8%`
- **Track Background:** Dark `white @ 9%` / Light `black @ 8%`
- **Provider Identity Marks (subtle authored vector badges):**
  - Claude: `#D97757` (terracotta)
  - Codex: `#10A37F` (emerald-teal)
  - Antigravity: `#4C8DF6` (cobalt)
- **Semantic Quota States (always paired with text/icon cues):**
  - Healthy (`< 70%` used): Dark `#38C976` / Light `#18864B`
  - Caution (`70–89%` used): Dark `#E8A23B` / Light `#B8730B`
  - Critical / Exhausted (`>= 90%` used): Dark `#F05A5A` / Light `#C92A2A`

## Craft Floor Commitments
- No eyebrow/kicker labels above headings.
- No one-sided colored accent bars on cards.
- No emoji standing in for icons — SF Symbols + geometric vector marks only.
- No nested cards or gratuitous blur/glow decoration.
- Full coverage of loaded, skeleton loading, refreshing, stale cache, T3 offline/error, and empty states.
- Motion restricted to purposeful 180ms ease-out state transitions; honors Reduce Motion.
