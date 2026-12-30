#!/usr/bin/env bash
# QuotaBar passive Claude Code statusline hook (ToS-safe, zero network calls).
# Reads Claude Code's statusline JSON from stdin and writes ONLY sanitized
# rate_limits metadata to ~/.config/quotabar/claude/<account>.json.
# Prints nothing to stdout so it can be chained safely inside any statusline.sh.

set -euo pipefail

OUT_DIR="${QUOTABAR_CLAUDE_DIR:-$HOME/.config/quotabar/claude}"
mkdir -p "$OUT_DIR"

# Derive account name cleanly from CLAUDE_CONFIG_DIR (supports multiple accounts)
CFG_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
CFG_BASE="$(basename "$CFG_DIR")"
if [ "$CFG_BASE" = ".claude" ]; then
  ACCOUNT_ID="claude-1"
  DISPLAY_NAME="Claude"
else
  ACCOUNT_ID="$(printf '%s' "$CFG_BASE" | sed 's/^\.//; s/[^a-zA-Z0-9_-]/-/g')"
  SUFFIX="$(printf '%s' "$CFG_BASE" | sed -n 's/.*[-_]\([0-9][0-9]*\)$/\1/p')"
  if [ -n "$SUFFIX" ]; then
    DISPLAY_NAME="Claude $SUFFIX"
  else
    DISPLAY_NAME="Claude ($ACCOUNT_ID)"
  fi
fi

INPUT="$(cat)"
[ -z "$INPUT" ] && exit 0

OUT_FILE="$OUT_DIR/${ACCOUNT_ID}.json"
TMP_FILE="$OUT_DIR/.${ACCOUNT_ID}.json.tmp.$$"

if command -v jq >/dev/null 2>&1; then
  NOW="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
  printf '%s' "$INPUT" | jq -c \
    --arg id "$ACCOUNT_ID" \
    --arg name "$DISPLAY_NAME" \
    --arg now "$NOW" \
    'if .rate_limits then {
      account_id: $id,
      display_name: $name,
      updated_at: $now,
      rate_limits: .rate_limits
    } else empty end' > "$TMP_FILE" 2>/dev/null || { rm -f "$TMP_FILE"; exit 0; }
elif command -v python3 >/dev/null 2>&1; then
  printf '%s' "$INPUT" | python3 - "$ACCOUNT_ID" "$DISPLAY_NAME" > "$TMP_FILE" 2>/dev/null <<'PY' || { rm -f "$TMP_FILE"; exit 0; }
import datetime, json, sys
try:
    data = json.load(sys.stdin)
except Exception:
    sys.exit(0)
rl = data.get("rate_limits")
if not isinstance(rl, dict) or not rl:
    sys.exit(0)
out = {
    "account_id": sys.argv[1],
    "display_name": sys.argv[2],
    "updated_at": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    "rate_limits": rl,
}
print(json.dumps(out, separators=(",", ":")))
PY
else
  exit 0
fi

if [ -s "$TMP_FILE" ]; then
  mv -f "$TMP_FILE" "$OUT_FILE"
else
  rm -f "$TMP_FILE"
fi
