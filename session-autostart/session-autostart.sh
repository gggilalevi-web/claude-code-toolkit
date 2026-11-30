#!/usr/bin/env bash
# session-autostart.sh - starts Claude Code sessions (sessions-kit) that the planning chat
# released on a repo's `plan` branch, so nobody has to type `s N` on the server.
#
#   session-autostart.sh                 run forever (the systemd user service, see install.sh)
#   session-autostart.sh --once          one round, then exit (tests, end-to-end proof)
#   session-autostart.sh --check         print repos, today's markers and their state; start nothing
#   session-autostart.sh --add-repo DIR  check DIR and add it to the repos file
#   session-autostart.sh --add-repo DIR --pending
#                                        the same, before the kit is on DIR's checkout (its
#                                        install PR is not merged yet): start.sh may be missing
#   session-autostart.sh --init-repos    create an empty repos file if there is none
#
# The contract (see README.md): a file `go/<YYYY-MM-DD>/<N>` on <remote>/plan releases
# `prompts/<YYYY-MM-DD>/<N>.md`. Every SESSION_AUTOSTART_INTERVAL seconds, for each repo in
# the repos file (main checkouts, one per line), it fetches plan and starts <N> when ALL hold:
#   - the marker's date is the repo's today (only go/<today>/ is ever listed);
#   - <N> matches start.sh's own regex, and prompts/<today>/<N>.md exists on <remote>/plan;
#   - this (repo, date, N) has no state file yet (one attempt per marker, never a retry);
#   - no tmux session s<N> (dots -> dashes) exists.
# It then runs `<repo>/scripts/session/start.sh <N> --date <today> --detached` in the repo.
# The repo's today and remote are SESSIONS_TZ and SESSIONS_REMOTE from its
# scripts/session/config.sh (read as text, never sourced); without them, the system time
# zone and origin, the same defaults start.sh uses.
#
# Safety: only that one script is executed, only with a validated <N> and a date the tool
# computed itself. Marker contents are never read; marker names are only matched against the
# regex and never reach a shell or a command line before they pass it. Nothing is written to
# any git branch (fetch only). Journal: one line per event, nothing when idle.

set -uo pipefail
export LC_ALL=C # ASCII-only [A-Za-z] in the regex, whatever the installing shell's locale

INTERVAL="${SESSION_AUTOSTART_INTERVAL:-30}"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}"
REPOS_FILE="${SESSION_AUTOSTART_REPOS_FILE:-$CONFIG_DIR/session-autostart/repos}"
STATE_ROOT="${XDG_STATE_HOME:-$HOME/.local/state}/session-autostart"
KEEP_DAYS=7
START_TIMEOUT="${SESSION_AUTOSTART_START_TIMEOUT:-1200}" # npm install takes a few minutes at most
N_RE='^[A-Za-z0-9]+(\.[A-Za-z0-9]+)*$'                  # the same regex as start.sh
UNIT=session-autostart.service
# Per repo, set by repo_settings: its time zone ("" = system), remote and plan ref.
R_TZ="" R_REMOTE=origin PLAN_REF=refs/remotes/origin/plan R_PROBLEM=""

log() { printf '%s\n' "$*"; }
today() { if [ -n "${1:-}" ]; then TZ=$1 date +%F; else date +%F; fi; } # [tz]
now() { date -Is; }
# For log lines and state files: printable ASCII only, one line, bounded.
clean() { printf '%s' "$1" | tr -c '[:print:]' '?' | cut -c1-300; }

# start.sh must not think it runs inside a session's tmux, and git must not use a foreign repo.
unset START_SH_IN_TMUX TMUX GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
export GIT_TERMINAL_PROMPT=0

[[ $INTERVAL =~ ^[1-9][0-9]*$ ]] || { echo "SESSION_AUTOSTART_INTERVAL must be a whole number of seconds >= 1" >&2; exit 2; }
[[ $START_TIMEOUT =~ ^[1-9][0-9]*$ ]] || { echo "SESSION_AUTOSTART_START_TIMEOUT must be a whole number of seconds >= 1" >&2; exit 2; }
[ -z "${SESSION_AUTOSTART_REPOS:-}" ] ||
  echo "SESSION_AUTOSTART_REPOS is no longer read: list the repos in $REPOS_FILE (install.sh <repo> adds one)" >&2

# --- repos ---------------------------------------------------------------------------------
# The repos file: one main checkout per line; blank lines and "#" lines ignored; a leading
# ~ is expanded. Read again every round, so an edit takes effect without a restart.
repo_list() { # -> array REPO_LIST; returns 1 (and sets REPO_LIST_PROBLEM) if there is none
  local line
  REPO_LIST=() REPO_LIST_PROBLEM=""
  if [ ! -f "$REPOS_FILE" ]; then
    REPO_LIST_PROBLEM="no repos file $REPOS_FILE (add a repo: install.sh <repo>)"
    return 1
  fi
  while IFS= read -r line || [ -n "$line" ]; do
    line=${line#"${line%%[![:space:]]*}"} # trim
    line=${line%"${line##*[![:space:]]}"}
    [ -n "$line" ] && [[ $line != \#* ]] || continue
    REPO_LIST+=("${line/#\~/$HOME}")
  done <"$REPOS_FILE"
  if ((${#REPO_LIST[@]} == 0)); then
    REPO_LIST_PROBLEM="no repos listed in $REPOS_FILE"
    return 1
  fi
}

# A configured repo must be a main checkout (not a session worktree) with start.sh in it.
repo_problem() { # repo -> prints the problem, or nothing when usable
  local r=$1 top gd cd
  [[ $r == /* ]] || { echo "not an absolute path"; return; }
  [ -d "$r" ] || { echo "no such directory"; return; }
  top=$(git -C "$r" rev-parse --show-toplevel 2>/dev/null) || { echo "not a git checkout"; return; }
  [ "$top" = "$(cd "$r" && pwd -P)" ] || { echo "not the top of its checkout ($top)"; return; }
  gd=$(git -C "$r" rev-parse --absolute-git-dir 2>/dev/null)
  cd=$(cd "$r" && cd "$(git rev-parse --git-common-dir)" && pwd -P)
  [ "$gd" = "$cd" ] || { echo "a session worktree, not the main checkout"; return; }
  [ -x "$r/scripts/session/start.sh" ] || { echo "no executable scripts/session/start.sh"; return; }
}

conf_value() { # repo NAME -> NAME's value in scripts/session/config.sh; 1 if not a plain value
  local f="$1/scripts/session/config.sh" line
  [ -f "$f" ] || return 0
  line=$(grep -E "^[[:space:]]*$2=" "$f" 2>/dev/null | tail -n 1)
  [ -n "$line" ] || return 0
  [[ $line =~ ^[[:space:]]*$2=[\"\']?([A-Za-z0-9_+./-]*)[\"\']?[[:space:]]*$ ]] || return 1
  printf '%s' "${BASH_REMATCH[1]}"
}

repo_settings() { # repo -> sets R_TZ, R_REMOTE, PLAN_REF; 1 and R_PROBLEM if unusable
  local tz remote
  R_PROBLEM=""
  tz=$(conf_value "$1" SESSIONS_TZ) || { R_PROBLEM="SESSIONS_TZ in scripts/session/config.sh is not a plain value"; return 1; }
  remote=$(conf_value "$1" SESSIONS_REMOTE) || { R_PROBLEM="SESSIONS_REMOTE in scripts/session/config.sh is not a plain value"; return 1; }
  remote=${remote:-origin}
  [[ $remote =~ ^[A-Za-z0-9_][A-Za-z0-9._-]*$ && $remote != *..* ]] || { R_PROBLEM="SESSIONS_REMOTE=$remote is not a valid remote name"; return 1; }
  # A misspelt zone would silently mean UTC, and so the wrong day.
  if [ -n "$tz" ] && { [[ $tz == *..* || $tz == /* ]] || { [ -d /usr/share/zoneinfo ] && [ ! -f "/usr/share/zoneinfo/$tz" ]; }; }; then
    R_PROBLEM="SESSIONS_TZ=$tz is not a known time zone"
    return 1
  fi
  R_TZ=$tz R_REMOTE=$remote PLAN_REF="refs/remotes/$remote/plan"
}

# Every child gets "9>&-": the round lock (fd 9) must not live on in a tmux server or an
# orphaned start.sh after the service stops.
fetch_plan() { # repo -> 0 on success; otherwise the error's last line on stdout
  local err
  err=$(timeout 120 git -C "$1" fetch --quiet "$R_REMOTE" "+refs/heads/plan:$PLAN_REF" 2>&1 9>&-) && return 0
  tail -n 1 <<<"$err"
  return 1
}

# --- state -------------------------------------------------------------------------------
# <state>/<repo-basename>/<date>/<N>              started|failed|skipped|starting <time> ...
# <state>/<repo-basename>/<date>/<N>-output.log  stdout+stderr of start.sh
# <state>/<repo-basename>/<date>/<N>-noprompt    "no prompt" was logged once
# <state>/<repo-basename>/<date>/invalid-<sha1>  an invalid marker name was logged once
# <N> never contains "-", so these names (and the "-tmp" files) cannot collide with a marker's.
write_state() { # file, line -> non-zero if it could not be written
  { printf '%s\n' "$2" >"$1-tmp" && mv -f "$1-tmp" "$1"; } 2>/dev/null
}

prune() { # repo state dir, today: drop date dirs older than KEEP_DAYS
  local dir=$1 cutoff d
  cutoff=$(TZ=UTC date -d "$2 -$KEEP_DAYS days" +%F)
  for d in "$dir"/*/; do
    d=${d%/}
    [ -d "$d" ] || continue
    case ${d##*/} in [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]) ;; *) continue ;; esac
    [[ ${d##*/} < $cutoff ]] && rm -rf -- "$d"
  done
}

# Today's markers on <remote>/plan: NUL-separated "<type> <name>" entries of go/<today>/.
markers() { # repo date
  git -C "$1" ls-tree -z "$PLAN_REF" "go/$2/" 2>/dev/null |
    while IFS= read -r -d '' entry; do
      # "<mode> SP <type> SP <object> TAB <path>"; the path is raw bytes (-z).
      local meta=${entry%%$'\t'*} path=${entry#*$'\t'} type
      type=$(cut -d' ' -f2 <<<"$meta")
      printf '%s %s\0' "$type" "${path#"go/$2/"}"
    done
}

declare -A FETCH_FAILING=()
LIST_SHOWN="" LIST_FAILING=""

round() { # one pass over all repos
  local day repo base sdir seen_bases=" " problem
  if ! repo_list; then
    [ "$LIST_FAILING" = "$REPO_LIST_PROBLEM" ] || log "idle: $(clean "$REPO_LIST_PROBLEM")"
    LIST_FAILING=$REPO_LIST_PROBLEM LIST_SHOWN=""
    return
  fi
  LIST_FAILING=""
  local shown
  shown=$(printf '%s ' "${REPO_LIST[@]}")
  # The service logs the list when it starts and whenever the file changes; --once doesn't.
  ((once)) || [ "$shown" = "$LIST_SHOWN" ] || log "repos: $(clean "${shown% }")"
  LIST_SHOWN=$shown
  for repo in "${REPO_LIST[@]}"; do
    base=$(basename "$repo")
    if [[ $seen_bases == *" $base "* ]]; then
      log "ignored repo $(clean "$repo"): another configured repo has the same name $(clean "$base")"
      continue
    fi
    seen_bases+="$base "
    problem=$(repo_problem "$repo")
    [ -n "$problem" ] || repo_settings "$repo" || problem=$R_PROBLEM
    if [ -n "$problem" ]; then
      [ -n "${FETCH_FAILING[$repo]:-}" ] || log "failed $(clean "$base"): repo $(clean "$repo") is unusable: $(clean "$problem")"
      FETCH_FAILING[$repo]=1
      continue
    fi
    local err
    if ! err=$(fetch_plan "$repo"); then
      [ -n "${FETCH_FAILING[$repo]:-}" ] || log "failed $base: fetch of plan: $(clean "$err")"
      FETCH_FAILING[$repo]=1
      continue
    fi
    day=$(today "$R_TZ")
    sdir="$STATE_ROOT/$base"
    # No record, no start: without one the one-attempt rule can't hold.
    if ! mkdir -p "$sdir/$day" 2>/dev/null || ! write_state "$sdir/$day/.writable" ok; then
      [ -n "${FETCH_FAILING[$repo]:-}" ] || log "failed $base: cannot write state in $(clean "$sdir/$day")"
      FETCH_FAILING[$repo]=1
      continue
    fi
    [ -z "${FETCH_FAILING[$repo]:-}" ] || log "recovered $base: plan fetched and state writable again"
    unset 'FETCH_FAILING[$repo]'
    prune "$sdir" "$day"

    # Under the round lock, a "starting" record means the run making it is gone (service
    # stopped or machine rebooted mid-start). Reported once; it is not tried again.
    local f fn
    for f in "$sdir/$day"/*; do
      fn=${f##*/}
      [ -f "$f" ] && [[ $fn =~ $N_RE ]] || continue
      [[ $(head -n 1 "$f") == starting* ]] || continue
      write_state "$f" "failed $(now) interrupted: the service stopped during this start; check tmux s${fn//./-}" &&
        log "failed $base $day $fn: interrupted (the service stopped during this start; check tmux s${fn//./-})"
    done

    local type n
    while IFS= read -r -d '' item; do
      type=${item%% *} n=${item#* }
      if [ "$type" != blob ] || ! [[ $n =~ $N_RE ]]; then
        # Never used anywhere: only its hash names the "logged once" note.
        local h
        h=$(printf '%s' "$n" | sha1sum | cut -c1-16)
        if [ ! -e "$sdir/$day/invalid-$h" ]; then
          : >"$sdir/$day/invalid-$h"
          log "ignored $base $day: invalid marker name go/$day/$(clean "$n")"
        fi
        continue
      fi
      handle "$repo" "$base" "$sdir/$day" "$day" "$n"
    done < <(markers "$repo" "$day")
  done
}

handle() { # repo base daydir date N   (N already validated)
  local repo=$1 base=$2 dd=$3 day=$4 n=$5 tsess out rc last
  [ -e "$dd/$n" ] && return # attempted before: started, failed or skipped
  if [ "$(git -C "$repo" cat-file -t "$PLAN_REF:prompts/$day/$n.md" 2>/dev/null)" != blob ]; then
    if [ ! -e "$dd/$n-noprompt" ]; then
      : >"$dd/$n-noprompt"
      log "ignored $base $day $n: no prompt at prompts/$day/$n.md"
    fi
    return
  fi
  # Starts earlier in this round can take minutes: right before this one, fetch again and
  # make sure the day hasn't ended and the marker and prompt are still on plan.
  fetch_plan "$repo" >/dev/null || return # tried next round; nothing recorded
  [ "$(today "$R_TZ")" = "$day" ] || return
  [ "$(git -C "$repo" cat-file -t "$PLAN_REF:go/$day/$n" 2>/dev/null)" = blob ] || return # cancelled
  [ "$(git -C "$repo" cat-file -t "$PLAN_REF:prompts/$day/$n.md" 2>/dev/null)" = blob ] || return
  log "released $base $day $n"
  tsess="s${n//./-}"
  if tmux has-session -t "=$tsess" 2>/dev/null 9>&-; then
    write_state "$dd/$n" "skipped $(now) tmux $tsess exists" ||
      { log "failed $base $day $n: cannot write its state; not started"; return; }
    log "skipped $base $day $n: tmux $tsess exists"
    return
  fi
  # Recorded before the attempt: a crash mid-start must not lead to a second attempt.
  write_state "$dd/$n" "starting $(now)" ||
    { log "failed $base $day $n: cannot write its state; not started"; return; }
  out="$dd/$n-output.log"
  (cd "$repo" && exec timeout "$START_TIMEOUT" ./scripts/session/start.sh "$n" --date "$day" --detached) \
    </dev/null >"$out" 2>&1 9>&-
  rc=$?
  last=$(clean "$(grep -v '^[[:space:]]*$' "$out" | tail -n 1)")
  if ((rc == 0)); then
    write_state "$dd/$n" "started $(now) $last"
    log "started $base $day $n: $last"
  else
    ((rc == 124)) && last="timed out after ${START_TIMEOUT}s; $last"
    write_state "$dd/$n" "failed $(now) $last"
    log "failed $base $day $n: $last (exit $rc, output in $out)"
  fi
}

# --- --add-repo -----------------------------------------------------------------------------
init_repos() { # creates the repos file (comments only) if there is none
  [ ! -f "$REPOS_FILE" ] || return 0
  mkdir -p "$(dirname "$REPOS_FILE")" || return 1
  cat >"$REPOS_FILE" <<'EOF' || return 1
# Repos session-autostart watches: the main checkout of each, one absolute path per line
# (a leading ~ is expanded). Blank lines and lines starting with # are ignored.
# Read again every round: no restart needed after an edit.
# To add one with a check first: session-autostart.sh --add-repo <path> (install.sh <path> does it too).
EOF
}

add_repo() { # dir [pending] -> adds its absolute path to the repos file unless listed; 1 if unusable
  # pending=1: the kit's install PR is not merged yet, so start.sh may be missing from the
  # checkout. Everything else is still checked. The service reports such a repo as unusable
  # (once) until start.sh is there, then as recovered.
  local r=$1 pending=${2:-0} abs problem l
  case $r in *$'\n'*) echo "add-repo: a path with a newline can't be listed" >&2; return 1 ;; esac
  [ -d "$r" ] || { echo "add-repo: $r: no such directory" >&2; return 1; }
  abs=$(cd "$r" && pwd -P)
  problem=$(repo_problem "$abs")
  ((pending)) && [ "$problem" = "no executable scripts/session/start.sh" ] && problem=""
  [ -n "$problem" ] || repo_settings "$abs" || problem=$R_PROBLEM
  [ -z "$problem" ] || { echo "add-repo: $abs is unusable: $problem" >&2; return 1; }
  init_repos || return 1
  if repo_list; then
    for l in "${REPO_LIST[@]}"; do
      if [ -d "$l" ] && [ "$(cd "$l" && pwd -P)" = "$abs" ]; then
        echo "already listed: $abs"
        return 0
      fi
      if [ "$(basename "$l")" = "$(basename "$abs")" ]; then
        echo "add-repo: $l, already listed, has the same name as $abs (state is kept per name)" >&2
        return 1
      fi
    done
  fi
  printf '%s\n' "$abs" >>"$REPOS_FILE" || return 1
  echo "added $abs to $REPOS_FILE"
  [ -x "$abs/scripts/session/start.sh" ] ||
    echo "note: $abs has no scripts/session/start.sh yet; sessions start there once the kit is merged and pulled"
}

# --- --check ------------------------------------------------------------------------------
service_env() { # NAME -> value of Environment="NAME=..." in the installed unit file, if any
  local f="$CONFIG_DIR/systemd/user/$UNIT" v
  [ -f "$f" ] || return 0
  v=$(sed -n "s/^Environment=\"$1=\(.*\)\"\$/\1/p" "$f" | tail -n 1)
  printf '%s' "${v//%%/%}"
}

check() {
  local spath day repo base sdir type n st c problem
  spath=$(service_env PATH)
  if [ -z "${SESSION_AUTOSTART_REPOS_FILE:-}" ]; then
    c=$(service_env SESSION_AUTOSTART_REPOS_FILE)
    REPOS_FILE=${c:-$REPOS_FILE}
  fi
  if [ -n "$spath" ]; then
    echo "service PATH: $spath"
  else
    echo "service PATH: (service not installed; using this shell's PATH)"
    spath=$PATH
  fi
  for c in tmux claude git node npm; do
    printf '  %-7s %s\n' "$c" "$(PATH=$spath command -v "$c" || echo 'NOT FOUND')"
  done
  printf 'service: %s\n' "$(systemctl --user is-active "$UNIT" 2>/dev/null || true)"
  echo "repos file: $REPOS_FILE"
  repo_list || { echo "  $REPO_LIST_PROBLEM"; return; }
  for repo in "${REPO_LIST[@]}"; do
    base=$(basename "$repo")
    echo "repo $repo"
    problem=$(repo_problem "$repo")
    [ -n "$problem" ] || repo_settings "$repo" || problem=$R_PROBLEM
    if [ -n "$problem" ]; then echo "  unusable: $problem"; continue; fi
    day=$(today "$R_TZ")
    echo "  today (${R_TZ:-system time zone}): $day"
    grep -q -- '--detached' "$repo/scripts/session/start.sh" ||
      echo "  start.sh has no --detached yet: update sessions-kit in $repo"
    [ ! -f "$repo/package.json" ] || PATH=$spath command -v npm >/dev/null ||
      echo "  has package.json but npm is NOT FOUND on the service PATH"
    if fetch_plan "$repo" >/dev/null; then
      echo "  $R_REMOTE/plan: fetched"
    elif git -C "$repo" rev-parse -q --verify "$PLAN_REF" >/dev/null; then
      echo "  $R_REMOTE/plan: fetch FAILED, showing the last fetched state"
    else
      echo "  $R_REMOTE/plan: missing"
      continue
    fi
    sdir="$STATE_ROOT/$base/$day"
    local any=0
    while IFS= read -r -d '' item; do
      any=1 type=${item%% *} n=${item#* }
      if [ "$type" != blob ] || ! [[ $n =~ $N_RE ]]; then
        echo "  go/$day/$(clean "$n"): invalid name, ignored"
        continue
      fi
      if [ -e "$sdir/$n" ]; then
        st=$(cat "$sdir/$n")
      elif [ "$(git -C "$repo" cat-file -t "$PLAN_REF:prompts/$day/$n.md" 2>/dev/null)" != blob ]; then
        st="waiting: no prompts/$day/$n.md yet"
      elif PATH=$spath tmux has-session -t "=s${n//./-}" 2>/dev/null; then
        st="pending: tmux s${n//./-} exists, will be skipped"
      else
        st="pending: starts at the next round"
      fi
      echo "  go/$day/$n: $(clean "$st")"
    done < <(markers "$repo" "$day")
    ((any)) || echo "  no markers for $day"
  done
}

# --- main -----------------------------------------------------------------------------------
usage="usage: session-autostart.sh [--once | --check | --add-repo DIR [--pending] | --init-repos]"
case ${1:-} in
--check) [ $# -eq 1 ] || { echo "$usage" >&2; exit 2; }; check; exit 0 ;;
--add-repo)
  if [ $# -eq 2 ]; then add_repo "$2"
  elif [ $# -eq 3 ] && [ "$3" = --pending ]; then add_repo "$2" 1
  else echo "$usage" >&2; exit 2; fi
  exit ;;
--init-repos)
  [ $# -eq 1 ] || { echo "$usage" >&2; exit 2; }
  if [ -f "$REPOS_FILE" ]; then echo "repos file exists: $REPOS_FILE"; exit 0; fi
  init_repos || { echo "init-repos: cannot create $REPOS_FILE" >&2; exit 1; }
  echo "created $REPOS_FILE (no repos yet)"
  exit 0 ;;
--once) [ $# -eq 1 ] || { echo "$usage" >&2; exit 2; }; once=1 ;;
"") once=0 ;;
*) echo "$usage" >&2; exit 2 ;;
esac

# One round at a time, also between the service and a manual --once.
mkdir -p "$STATE_ROOT"
exec 9>"$STATE_ROOT/.lock"
locked_round() {
  if flock -w 1800 9; then
    round
    flock -u 9
  else
    log "busy: another run held the round lock for 30 min; skipping this round"
  fi
}

if ((once)); then
  locked_round
  exit 0
fi
log "watching the repos in $(clean "$REPOS_FILE") every ${INTERVAL}s"
while true; do
  locked_round
  sleep "$INTERVAL"
done
