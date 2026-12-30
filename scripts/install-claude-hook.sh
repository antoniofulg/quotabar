#!/usr/bin/env bash
# Installs QuotaBar's passive Claude Code statusline hook into ~/.config/quotabar/
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TARGET_DIR="$HOME/.config/quotabar"
TARGET_HOOK="$TARGET_DIR/claude-statusline-hook.sh"

mkdir -p "$TARGET_DIR/claude"
cp "$SCRIPT_DIR/claude-statusline-hook.sh" "$TARGET_HOOK"
chmod +x "$TARGET_HOOK"

echo "Installed passive Claude hook at: $TARGET_HOOK"
echo ""
echo "Next step — chain it inside your Claude Code statusline script (~/.claude/statusline.sh):"
echo ""
echo '  quotabar_hook="$HOME/.config/quotabar/claude-statusline-hook.sh"'
echo '  if [ -x "$quotabar_hook" ]; then'
echo '    printf '\''%s'\'' "$input" | "$quotabar_hook" >/dev/null 2>&1 &'
echo '  fi'
echo ""
echo "Or set it directly as your Claude Code statusLine command in ~/.claude/settings.json if you do not have one yet."
