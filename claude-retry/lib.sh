# lib.sh - shared by claude-retry.sh and test.sh (sourced, not run).
#
# Per-pane backoff. One "episode" per pane: it starts when the pane is first seen idle
# after a transient API error, and ends when the pane is idle without that error (a retry
# worked, or you handled it yourself). Within an episode the watcher types "try again"
# at the times in CLAUDE_RETRY_BACKOFF, counted from when the error was first seen
# (default 60,180,600 = after 1, 3 and 10 minutes). If the API was down when a retry
# was due, that retry waits, is not counted, and the later ones keep their spacing.
# After the last retry has failed it logs "leaving it to you" and types nothing more
# in that pane until the episode ends.

: "${HERE:?HERE must be set before sourcing lib.sh}"
STATE_DIR="${STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/claude-retry}"
LOG="${LOG:-$STATE_DIR/claude-retry.log}"
INTERVAL="${CLAUDE_RETRY_INTERVAL:-60}"
BACKOFF="${CLAUDE_RETRY_BACKOFF:-60,180,600}"
IFS=',' read -r -a BACKOFF_STEPS <<< "$BACKOFF"
for _s in "${BACKOFF_STEPS[@]}"; do
  case "$_s" in ''|*[!0-9]*) echo "CLAUDE_RETRY_BACKOFF must be comma-separated seconds, got '$BACKOFF'" >&2; exit 2 ;; esac
done
case "$INTERVAL" in ''|*[!0-9]*|0) echo "CLAUDE_RETRY_INTERVAL must be a positive number of seconds" >&2; exit 2 ;; esac
mkdir -p "$STATE_DIR"

HEALTH=""        # "", up or down - reset at the start of every loop, filled on first need
LAST_HEALTH=""   # last loop's result, so "API down" is logged once per outage

now() { date +%s; }
log() { printf '%s %s\n' "$(date '+%F %T')" "$*" >> "$LOG"; }

# Keep the log small: last 2000 lines.
trim_log() {
  [ -f "$LOG" ] && [ "$(wc -l < "$LOG")" -gt 4000 ] && tail -n 2000 "$LOG" > "$LOG.tmp" && mv "$LOG.tmp" "$LOG"
}

pane_key() { printf '%s' "$1" | tr -c 'A-Za-z0-9' '_'; }

# State file per pane: "<first seen> <retries typed> <last retry time> <gave up 0|1>"
read_state() {
  local f="$STATE_DIR/$1.state"
  if [ -f "$f" ] && read -r S_FIRST S_TRIES S_LAST S_GAVEUP < "$f"; then return 0; fi
  S_FIRST=""; S_TRIES=0; S_LAST=0; S_GAVEUP=0; return 1
}
write_state() { printf '%s %s %s %s\n' "$S_FIRST" "$S_TRIES" "$S_LAST" "$S_GAVEUP" > "$STATE_DIR/$1.state"; }
clear_state() { rm -f "$STATE_DIR/$1.state"; }

# backoff_action <now> (uses S_*): prints "due", "wait <seconds>" or "exhausted".
backoff_action() {
  local t=$1 n=$S_TRIES due gap
  if [ "$n" -ge "${#BACKOFF_STEPS[@]}" ]; then echo exhausted; return; fi
  if [ "$n" -eq 0 ]; then
    due=$((S_FIRST + BACKOFF_STEPS[0]))
  else
    gap=$((BACKOFF_STEPS[n] - BACKOFF_STEPS[n - 1])); [ "$gap" -lt 0 ] && gap=0
    due=$((S_LAST + gap))
  fi
  if [ "$t" -ge "$due" ]; then echo due; else echo "wait $((due - t))"; fi
}

# health_ok: runs health.py at most once per loop (shared by all panes).
health_ok() {
  if [ -z "$HEALTH" ]; then
    local out
    if out=$(python3 "$HERE/health.py" < /dev/null 2>&1); then
      HEALTH=up
      [ "$LAST_HEALTH" = down ] && log "API reachable again (${out#up: })"
    else
      HEALTH=down
      [ "$LAST_HEALTH" != down ] && log "API down, waiting (${out#down: })"
    fi
    LAST_HEALTH=$HEALTH
  fi
  [ "$HEALTH" = up ]
}

send_try_again() { tmux send-keys -t "$1" -l "try again" && sleep 0.3 && tmux send-keys -t "$1" Enter; }

# handle_pane <pane> <label> <decision: yes|working|no>
#   yes     = should_retry.py says: idle right after a transient API error
#   working = not that, but Claude is busy (e.g. a retry is running) - episode kept
#   no      = anything else - episode over
handle_pane() {
  local pane=$1 label=$2 decision=$3 key t action
  key=$(pane_key "$pane"); t=$(now)
  if [ "$decision" != yes ]; then
    [ "$decision" = working ] && return 0
    if read_state "$key"; then
      [ "$S_TRIES" -gt 0 ] && log "$label: no longer stuck after $S_TRIES retries"
      clear_state "$key"
    fi
    return 0
  fi
  if ! read_state "$key"; then
    S_FIRST=$t; write_state "$key"
    log "$label: transient API error, first retry in ${BACKOFF_STEPS[0]:-?}s"
  fi
  action=$(backoff_action "$t")
  case "$action" in
    exhausted)
      if [ "$S_GAVEUP" = 0 ]; then
        log "$label: still failing after $S_TRIES retries - leaving it to you"
        S_GAVEUP=1; write_state "$key"
      fi
      return 0 ;;
    wait*) return 0 ;;
  esac
  health_ok || return 0
  if ! send_try_again "$pane"; then log "$label: could not type into the pane"; return 0; fi
  S_TRIES=$((S_TRIES + 1)); S_LAST=$t; write_state "$key"
  log "$label: API error, typed \"try again\" ($S_TRIES/${#BACKOFF_STEPS[@]})"
}

# pane_decision <pane>: prints yes|working|no for a live tmux pane.
pane_decision() {
  local screen
  screen=$(tmux capture-pane -p -e -t "$1" -S -60 2>/dev/null) || { echo no; return; }
  if printf '%s\n' "$screen" | python3 "$HERE/should_retry.py" 2>/dev/null; then echo yes
  elif printf '%s\n' "$screen" | python3 "$HERE/should_retry.py" --working 2>/dev/null; then echo working
  else echo no; fi
}
