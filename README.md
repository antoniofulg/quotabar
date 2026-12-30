# QuotaBar

A lightweight native **macOS** menu bar and compact floating HUD app (**Swift 6 + SwiftUI + AppKit**) to monitor real-time AI subscription limits, rolling window pace, weekly reset banks, and 7-day usage across **Claude**, **OpenAI Codex**, and **Google Antigravity**.

<p align="center">
  <img src="docs/screenshots/menubar-dark.png" height="36" alt="QuotaBar in the macOS menu bar" />
</p>

<p align="center">
  <img src="docs/screenshots/limits-dark.png" width="260" alt="QuotaBar — Limits (Dark Mode)" />
  &nbsp;
  <img src="docs/screenshots/limits-light.png" width="260" alt="QuotaBar — Limits (Light Mode)" />
  &nbsp;
  <img src="docs/screenshots/weekly-dark.png" width="260" alt="QuotaBar — 7-Day Activity" />
</p>

## Highlights
- **Zero-click macOS menu bar:** Official vector brand marks for **Claude** (with `1`/`2` disambiguation badges for multi-account setups), **OpenAI (Codex)**, and **Google Antigravity** alongside live percentages — also switchable to compact micro-bars or text mode.
- **Configurable yellow warning threshold:** Highlights accounts in amber at or below `5%`, `10%`, `15%`, or `20%` remaining (default `≤ 20%`), and red when critical/exhausted.
- **Window Pace Tick:** A vertical tick mark on every quota bar shows the exact elapsed percentage of the rolling `5h` or `7d` window so you can tell in one glance whether you are spending under or over pace.
- **Weekly Reset Bank:** Displays banked manual reset credits reported by the provider (`resetCredits.availableCount` and `nextExpiresAt` expiry when present).
- **Compact Floating HUD + Popover:** Pin always-on-top, switch between Detailed and Compact views, toggle `% Left` vs `% Used`, and inspect 7-day token/API-equivalent activity.
- **Automatic Localization:** Follows macOS system language across **English**, **Português**, and **Español** (with manual override in the footer menu).
- **Ultra-lightweight:** `~0.0%` idle CPU, `~0.2%` RAM, 15s UI clock automatically suspended when hidden, and instant wake-from-sleep refresh.

---

## How Subscriptions & Quotas Are Read (Works With or Without T3 Code)

QuotaBar is designed so it **never** scrapes web UIs, **never** touches browser cookies/Keychain/OAuth tokens, and **never** makes direct HTTP requests to Anthropic, OpenAI, or Google (the Swift targets do not even import `URLSession`).

You can switch data sources anytime in the footer menu (**Data source**: `Automatic (T3 → Local)`, `T3 Code`, or `Standalone (no T3)`).

### Mode 1: T3 Code (Default when installed)
When T3 Code is running locally, QuotaBar runs its official local CLI commands via a non-blocking, byte-capped, sanitized-environment runner (`SubprocessRunner`):

1. **Subscription limits & reset banks:** `t3 usage limits`
   - Reads **cached** limits from T3 Code's local server ([docs](https://t3.codes/docs/usage#read-usage-from-the-cli)) — **never triggers provider polling** and **never consumes resets**.
   - Automatically discovers all configured accounts (`Claude 1`, `Claude 2`, `Codex`, `Antigravity`), including `limits.windows[]` and `limits.resetCredits`.
2. **7-day token & API-equivalent breakdown:** `t3 usage tokens --since YYYY-MM-DD --until YYYY-MM-DD`

### Mode 2: Standalone (No T3 Code Required!)
If you don't use T3 Code (or when T3 Code is closed in `Automatic` mode), QuotaBar combines **ToS-safe passive local sources**:

| Provider | Standalone Source | Extra API calls? | Setup |
|---|---|---|---|
| **Codex CLI** | Passive tail-read of `~/.codex/sessions/YYYY/MM/DD/*.jsonl` (`token_count.rate_limits`) | **Zero** | Automatic (just use Codex CLI) |
| **Claude Code** | Passive statusline snapshot files in `~/.config/quotabar/claude/*.json` | **Zero** | Run `./scripts/install-claude-hook.sh` and chain in `~/.claude/statusline.sh` |
| **Antigravity CLI** | Official read-only `agy usage --json` ([docs](https://antigravity.google/docs/cli/commands/usage/)) | Opt-in (≥ 3 min cooldown) | Enable in footer menu (**Advanced → Antigravity CLI fallback**) |

#### Setting up the passive Claude Code hook (Standalone)
Claude Code already passes `rate_limits.five_hour` and `rate_limits.seven_day` to its statusline command on every turn. To feed QuotaBar passively (including multiple accounts via `CLAUDE_CONFIG_DIR`):

```sh
./scripts/install-claude-hook.sh
```
Then add these 4 lines to your `~/.claude/statusline.sh` (or use `~/.config/quotabar/claude-statusline-hook.sh` directly as your `statusLine` command):
```sh
quotabar_hook="$HOME/.config/quotabar/claude-statusline-hook.sh"
if [ -x "$quotabar_hook" ]; then
  printf '%s' "$input" | "$quotabar_hook" >/dev/null 2>&1 &
fi
```
The hook writes **only** sanitized `rate_limits` metadata (no prompts, no workspace paths, no credentials) atomically to `~/.config/quotabar/claude/<account>.json`.

### Multi-Account Setup (e.g., Two Claude Accounts)
- **With T3 Code:** Configure a second Claude provider instance (e.g., `Claude 2` with `~/.claude-2`).
- **Standalone:** The passive hook automatically separates accounts by `CLAUDE_CONFIG_DIR` (`~/.claude` → `Claude`, `~/.claude-2` → `Claude 2`).
QuotaBar renders `①` / `②` badges automatically whenever multiple accounts share a provider.

---

## Requirements
- **macOS 14.0+** (Sonoma or newer)
- **Swift 6** / Xcode Command Line Tools (`xcode-select --install`)
- **Either** [T3 Code](https://t3.codes) **or** standalone local CLIs (`claude`, `codex`, and/or `agy`)

---

## Installation (Manual or via Coding Agent)

> **For AI Agents (Claude Code, Codex, Antigravity):** See [`AGENTS.md`](AGENTS.md) for the concise, step-by-step agent runbook.

### 1. Verify prerequisites
```sh
swift --version
which t3 || ls -l "$HOME/.t3/bin/t3"
t3 usage limits
```
If `t3 usage limits` fails, make sure **T3 Code** is open and has at least one provider signed in under **Settings → Providers**.

### 2. Clone, test, build, and install to `/Applications`
```sh
mkdir -p "$HOME/Developer/projects"
git clone https://github.com/antoniofulg/quotabar.git "$HOME/Developer/projects/quotabar"
cd "$HOME/Developer/projects/quotabar"

# Run unit & subprocess resilience tests
swift test

# Build release binary, generate AppIcon.icns, bundle & codesign
./scripts/bundle-app.sh

# Install into /Applications
pkill -x QuotaBar 2>/dev/null || true
rm -rf /Applications/QuotaBar.app
cp -R dist/QuotaBar.app /Applications/QuotaBar.app
codesign --verify --deep --strict /Applications/QuotaBar.app
```

### 3. Add CLI launcher & launch
```sh
mkdir -p "$HOME/.local/bin"
cat > "$HOME/.local/bin/quotabar" <<'EOF'
#!/bin/sh
exec open /Applications/QuotaBar.app "$@"
EOF
chmod +x "$HOME/.local/bin/quotabar"

open /Applications/QuotaBar.app
```

### 4. Verify running health
```sh
sleep 3
PID=$(pgrep -x QuotaBar | head -n 1)
ps -p "$PID" -o pid,pcpu,pmem,rss,comm
```
Expected: `QuotaBar` running from `/Applications/QuotaBar.app/Contents/MacOS/QuotaBar` with near `0%` idle CPU and ~`0.2%` RAM.

### 5. Optional: Launch at login
Open macOS Login Items and add `QuotaBar`:
```sh
open "x-apple.systempreferences:com.apple.LoginItems-Settings.extension"
```

---

## Updating
```sh
cd "$HOME/Developer/projects/quotabar"
git pull
swift test
./scripts/bundle-app.sh
pkill -x QuotaBar 2>/dev/null || true
rm -rf /Applications/QuotaBar.app
cp -R dist/QuotaBar.app /Applications/QuotaBar.app
codesign --verify --deep --strict /Applications/QuotaBar.app
open /Applications/QuotaBar.app
```

## CLI Flags & Preferences
- Launch menu-bar-only (no initial floating HUD): `open -a /Applications/QuotaBar.app --args --menubar-only`
- Render sanitized documentation snapshots: `./dist/QuotaBar.app/Contents/MacOS/QuotaBar --snapshot out.png [--light] [--weekly] [--compact] [--menubar-preview] [--lang en|pt|es]`
- Preferences are stored in `UserDefaults` under bundle ID `dev.quotabar.app` (`refreshIntervalSeconds`, `displayMode`, `compactMode`, `menuBarStyle`, `floatingOnTop`, `warningRemainingThreshold`, `languagePreference`, `allowAgyFallback`).

## Project Structure
- `Sources/QuotaBarCore`: `Sendable` data models, `SubprocessRunner` (concurrent non-blocking `stdout`/`stderr` draining, byte caps, `SIGTERM → SIGKILL` escalation, cooperative cancellation), JSON parsers (`T3LimitsParser`, `T3TokensParser`, `AgyUsageParser`), localization (`EN`/`PT`/`ES`), and formatters.
- `Sources/QuotaBar`: Native SwiftUI + AppKit app (`NSStatusItem`, 2x pre-rasterized official provider logos, `NSPopover`, floating `NSPanel`, wake handling, idle clock suspension).
- `Tests/QuotaBarCoreTests`: Swift Testing unit & subprocess regression suite.
- `scripts/bundle-app.sh`: Release build, `.icns` icon generator, `Info.plist`, and ad-hoc codesign + strict verification.

## License
[MIT](LICENSE)
