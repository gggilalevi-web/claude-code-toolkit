#!/usr/bin/env bash
# Stops and removes the session-autostart user service. Sessions it already started keep
# running (their tmux sessions are not part of the service). The repos file and the state
# are kept unless you pass --purge. Lingering is left as it is (other services may need it).
set -uo pipefail
UNIT="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/session-autostart.service"
CONF_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/session-autostart"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/session-autostart"

systemctl --user disable --now session-autostart.service 2>/dev/null
rm -f "$UNIT"
rm -rf "${UNIT}.d"
systemctl --user daemon-reload 2>/dev/null
echo "session-autostart service removed."
if [ "${1:-}" = "--purge" ]; then
  rm -rf "$STATE_DIR" "$CONF_DIR"
  echo "Removed $STATE_DIR and $CONF_DIR."
else
  echo "Repos file kept in $CONF_DIR, state in $STATE_DIR (run with --purge to delete them)."
fi
