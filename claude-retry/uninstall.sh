#!/usr/bin/env bash
# Stops and removes the claude-retry user service. Keeps the log unless you pass --purge.
# Lingering (loginctl enable-linger) is left as it is, since other services may need it.
set -uo pipefail
UNIT="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/claude-retry.service"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/claude-retry"

systemctl --user disable --now claude-retry.service 2>/dev/null
rm -f "$UNIT"
rm -rf "${UNIT}.d"
systemctl --user daemon-reload 2>/dev/null
echo "claude-retry service removed."
if [ "${1:-}" = "--purge" ]; then
  rm -rf "$STATE_DIR"; echo "Removed $STATE_DIR."
else
  echo "Log and state kept in $STATE_DIR (run with --purge to delete them)."
fi
