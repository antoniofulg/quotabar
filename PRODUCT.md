# QuotaBar — Product Brief

## Purpose
QuotaBar is a lightweight native macOS menu bar and compact floating HUD utility that surfaces real-time AI subscription quotas, rolling session windows, weekly limits, and reset countdowns across all locally configured accounts (Claude, Codex, and Antigravity) without opening T3 Code's usage modal.

## Primary User & Context
- **User:** Developer actively juggling multiple AI coding subscriptions simultaneously (two Claude Ultra accounts, ChatGPT Pro Codex, and Google Antigravity).
- **Physical use scene:** macOS desktop in Dark Mode (with full Light Mode parity), glancing between coding sessions to decide which account has headroom before launching an agent run.
- **Core pain point:** Checking limits currently requires context-switching into T3 Code and opening the Usage view manually.

## Product Rules & Compliance
- **Official local CLIs only:** Reads cached subscription limits via `t3 usage limits` (which never consumes resets) and 7-day token activity via `t3 usage tokens`, with optional fallback to `agy usage --json` if T3 is offline and `agy` is signed in.
- **Zero credential handling:** Never reads browser cookies, OAuth secrets, or private session files directly.
- **Low overhead:** Polls on a configurable 30s / 1m / 2m / 5m cadence; ticks countdowns cleanly in-memory.

## Surface Mode
- **Mode:** `Operate` (compact daily utility — scanability, restraint, tabular numerals, native macOS affordances).
