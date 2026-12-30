# AGENTS.md — QuotaBar Agent Runbook

Instructions for AI coding agents (Claude Code, Codex, Antigravity) installing, verifying, or modifying **QuotaBar** on macOS.

## What QuotaBar Does
QuotaBar is a native macOS Swift 6 menu bar + floating HUD app that displays real-time AI subscription limits, rolling window pace, weekly reset banks, and 7-day token activity.

## How Subscription Data Is Read (Strict Rules)
QuotaBar supports `Automatic (T3 → Local)`, `T3 Code`, and `Standalone (no T3)`:
- **T3 Code (preferred when installed & running):**
  - `t3 usage limits` — reads cached limits from the running local T3 Code server (`accounts[].limits.windows[]` and `accounts[].limits.resetCredits`). Never triggers provider refreshes and never consumes resets.
  - `t3 usage tokens --since YYYY-MM-DD --until YYYY-MM-DD` — reads local 7-day UTC token/cost buckets.
- **Standalone (no T3 Code required):**
  - **Codex CLI:** passive tail-read of `~/.codex/sessions/YYYY/MM/DD/*.jsonl` (`event_msg` / `token_count.rate_limits`). Zero network calls.
  - **Claude Code:** passive JSON snapshots in `~/.config/quotabar/claude/*.json` written by `scripts/claude-statusline-hook.sh` (installed via `./scripts/install-claude-hook.sh`). Zero network calls.
  - **Antigravity CLI (opt-in, off by default):** `agy usage --json` with a ≥ 3-minute cooldown in automatic polling.
- **Hard invariants — never break these:**
  - Never add direct HTTP calls (`URLSession`) to Anthropic, OpenAI, or Google.
  - Never read browser cookies, Keychain items, OAuth tokens, or private auth files (`~/.claude`, `~/.codex`, etc.).
  - Never hardcode `/Users/<username>` paths; always use `$HOME`.
  - Keep subprocess execution non-blocking with concurrent `stdout`/`stderr` draining, byte caps, and allowlisted environment variables (`SubprocessRunner`).

## Install & Verify Procedure (macOS 14+)

Run these steps in order:

1. **Check prerequisites:**
   ```sh
   swift --version
   t3 usage limits | head -c 240
   ```
   - If `swift` is missing, stop and ask the user to install Xcode Command Line Tools (`xcode-select --install`).
   - If `t3` is missing or returns an offline error, note that **T3 Code** must be installed and open for live limits to populate (you can still build and install `QuotaBar.app`).

2. **Clone or update the repository (never hardcode username):**
   ```sh
   REPO_DIR="$HOME/Developer/projects/quotabar"
   if [ -d "$REPO_DIR/.git" ]; then
     git -C "$REPO_DIR" pull --ff-only
   else
     mkdir -p "$HOME/Developer/projects"
     git clone https://github.com/antoniofulg/quotabar.git "$REPO_DIR"
   fi
   ```

3. **Run unit tests and build the signed `.app` bundle:**
   ```sh
   cd "$HOME/Developer/projects/quotabar"
   swift test
   ./scripts/bundle-app.sh
   ```

4. **Install into `/Applications` and create `$HOME/.local/bin/quotabar`:**
   ```sh
   pkill -x QuotaBar 2>/dev/null || true
   rm -rf /Applications/QuotaBar.app
   cp -R "$HOME/Developer/projects/quotabar/dist/QuotaBar.app" /Applications/QuotaBar.app
   codesign --verify --deep --strict /Applications/QuotaBar.app

   mkdir -p "$HOME/.local/bin"
   printf '#!/bin/sh\nexec open /Applications/QuotaBar.app "$@"\n' > "$HOME/.local/bin/quotabar"
   chmod +x "$HOME/.local/bin/quotabar"
   ```

5. **Launch and verify runtime health:**
   ```sh
   open /Applications/QuotaBar.app
   sleep 3
   PID=$(pgrep -x QuotaBar | head -n 1)
   ps -p "$PID" -o pid,pcpu,pmem,rss,comm
   ```
   Confirm the process is running from `/Applications/QuotaBar.app/Contents/MacOS/QuotaBar` with low idle CPU (`< 2%`).

6. **Register in T3 Code (when T3 MCP tools are available):**
   If `t3_project_create` is available and `$HOME/Developer/projects/quotabar` is not already registered in `t3_project_list`, register it with title `"QuotaBar"` and quick-action scripts:
   - `Open QuotaBar`: `open /Applications/QuotaBar.app` (icon `play`, `async: true`)
   - `Build & Install`: `./scripts/bundle-app.sh && (pkill -x QuotaBar || true) && rm -rf /Applications/QuotaBar.app && cp -R dist/QuotaBar.app /Applications/QuotaBar.app && open /Applications/QuotaBar.app` (icon `build`)
   - `Run Tests`: `swift test` (icon `test`)

## Troubleshooting
- **No accounts shown / T3 offline:** Open T3 Code and confirm `t3 usage limits` outputs JSON with an `accounts` array.
- **Wrong language:** QuotaBar follows macOS `Locale.preferredLanguages` (`English`, `Português`, `Español`). Override anytime in the footer menu (`Language`).
- **Menu bar shows `—`:** The provider returned no active quota window for that account yet.
- **Public repo hygiene:** `--snapshot` defaults to sanitized demo data (`example.com`); never commit `--live` screenshots containing real emails.
