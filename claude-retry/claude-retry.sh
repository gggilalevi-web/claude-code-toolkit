#!/usr/bin/env bash
# claude-retry.sh - types "try again" into Claude Code tmux panes that stopped on a
# transient API error ("API Error: Connection lost mid-response" and the like).
#
# Runs forever as a systemd user service (see install.sh). Every CLAUDE_RETRY_INTERVAL
# seconds (60) it looks at every tmux pane of this user and asks should_retry.py whether
# that pane is Claude Code sitting idle right after such an error. If so, and its backoff
# says a retry is due, and the API is up (health.py), it types "try again" + Enter.
#
# Safety:
#   - only panes whose command is claude / node;
#   - nothing is typed if the input box holds anything you typed, if Claude is working,
#     if a newer message follows the error, if the error isn't transient, or if the
#     screen layout isn't recognised (should_retry.py);
#   - nothing is typed while the API is down (that doesn't count as a retry);
#   - per pane: retries after 1, 3 and 10 minutes (CLAUDE_RETRY_BACKOFF), then it leaves
#     the pane to you until the error clears;
#   - every action is logged to ~/.local/state/claude-retry/claude-retry.log.
#
# Usage: claude-retry.sh          run the watcher (what the service does)
#        claude-retry.sh --check  print the health check and the decision for every
#                                 pane once, type nothing

set -uo pipefail
HERE="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
# shellcheck source=lib.sh
. "$HERE/lib.sh"

if [ "${1:-}" = "--check" ]; then
  python3 "$HERE/health.py" < /dev/null
  echo "backoff: ${BACKOFF} s after the error is first seen; interval ${INTERVAL}s"
  tmux list-panes -a -F '#{session_name}:#{window_index}.#{pane_index}|#{pane_current_command}' 2>/dev/null |
  while IFS='|' read -r pane cmd; do
    reason=$(tmux capture-pane -p -e -t "$pane" -S -60 | python3 "$HERE/should_retry.py" 2>&1 >/dev/null)
    extra=""
    if read_state "$(pane_key "$pane")"; then
      if [ "$S_GAVEUP" = 1 ]; then extra=" [left to you after $S_TRIES retries]"
      else extra=" [retries so far: $S_TRIES/${#BACKOFF_STEPS[@]}, next: $(backoff_action "$(now)")]"; fi
    fi
    printf '%-12s %-8s %s%s\n' "$pane" "$cmd" "$reason" "$extra"
  done
  exit 0
fi

log "started (interval ${INTERVAL}s, backoff ${BACKOFF}s)"
while true; do
  trim_log
  HEALTH=""
  seen=" "
  if tmux ls >/dev/null 2>&1; then
    while IFS='|' read -r pane cmd session; do
      case "$cmd" in claude|node|claude-*) ;; *) continue ;; esac
      seen+="$(pane_key "$pane") "
      handle_pane "$pane" "$session ($pane)" "$(pane_decision "$pane")" < /dev/null
    done < <(tmux list-panes -a -F '#{session_name}:#{window_index}.#{pane_index}|#{pane_current_command}|#{session_name}' 2>/dev/null)
  fi
  # Forget panes that closed or no longer run Claude, so a reused pane starts clean.
  for f in "$STATE_DIR"/*.state; do
    [ -e "$f" ] || continue
    k=$(basename "$f" .state)
    case "$seen" in *" $k "*) ;; *) rm -f "$f" ;; esac
  done
  sleep "$INTERVAL"
done
