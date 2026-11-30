#!/usr/bin/env bash
# Self-test for session-autostart.sh. No network, no real tmux, no real claude:
# each fake repo has a local bare "origin" with a plan branch, a stub start.sh that
# records its arguments, and a stub tmux on PATH. Exit 1 on any failure.
#
#   ./test.sh        (install.sh runs it before installing)
set -uo pipefail

HERE="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
TOOL="$HERE/session-autostart.sh"
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT

export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$T/gitconfig"
git config --file "$T/gitconfig" user.name test
git config --file "$T/gitconfig" user.email test@example.test
git config --file "$T/gitconfig" init.defaultBranch main
export XDG_STATE_HOME="$T/state" XDG_CONFIG_HOME="$T/config" # never the real unit or state
unset SESSION_AUTOSTART_INTERVAL SESSION_AUTOSTART_START_TIMEOUT SESSION_AUTOSTART_REPOS \
  SESSION_AUTOSTART_REPOS_FILE SESSION_AUTOSTART_PATH TMUX START_SH_IN_TMUX
REPOS_FILE="$XDG_CONFIG_HOME/session-autostart/repos"

# The fake repos have no SESSIONS_TZ, so their day is the system time zone's.
TODAY=$(date +%F)
YESTERDAY=$(TZ=UTC date -d "$TODAY -1 day" +%F)
TOMORROW=$(TZ=UTC date -d "$TODAY +1 day" +%F)

# --- stubs ------------------------------------------------------------------------------
mkdir -p "$T/bin" "$T/tmux"
cat >"$T/bin/tmux" <<'EOF'
#!/usr/bin/env bash
# Stub tmux: a session exists when $STUB_DIR/tmux/<name> exists.
printf 'tmux %s\n' "$*" >>"$STUB_DIR/tmux.log"
[ "$1" = has-session ] && [ "$2" = -t ] && [ -e "$STUB_DIR/tmux/${3#=}" ] && exit 0
exit 1
EOF
chmod +x "$T/bin/tmux"
export STUB_DIR="$T" PATH="$T/bin:$PATH"

# The stub start.sh every fake repo carries on main: records "<repo>|<args>" (the repo is
# its cwd); runs $STUB_DIR/hook-<N> first if present; hangs when $STUB_DIR/slow-<N> exists;
# fails when $STUB_DIR/fail-<N> exists.
cat >"$T/start.sh" <<'EOF'
#!/usr/bin/env bash
printf '%s|%s\n' "$(basename "$PWD")" "$*" >>"$STUB_DIR/calls.log"
[ ! -e "$STUB_DIR/hook-$1" ] || bash "$STUB_DIR/hook-$1"
[ ! -e "$STUB_DIR/slow-$1" ] || sleep 30
if [ -e "$STUB_DIR/fail-$1" ]; then
  echo "npm warn something"
  echo "start.sh: no prompt at plan:prompts/x/$1.md" >&2
  exit 1
fi
echo "session x | branch s/x | worktree /nowhere (new from origin/main)"
echo "started s${1//./-} (x) detached"
EOF

new_repo() { # name [config.sh content [remote name]]: bare origin + planner clone (writes plan) + main checkout
  local r=$1 conf=${2:-} remote=${3:-origin}
  git init -q --bare "$T/$r.git"
  git init -q "$T/seed-$r"
  (cd "$T/seed-$r" && mkdir -p scripts/session && cp "$T/start.sh" scripts/session/start.sh &&
    { [ -z "$conf" ] || printf '%s\n' "$conf" >scripts/session/config.sh; } &&
    chmod +x scripts/session/start.sh && git add . && git commit -qm main && git push -q "$T/$r.git" HEAD:main &&
    git checkout -q --orphan plan && git rm -rqf . && echo plan >README && git add . && git commit -qm plan &&
    git push -q "$T/$r.git" plan)
  git clone -q -o "$remote" "$T/$r.git" "$T/$r"
}
plan() { # repo, then shell steps run in its planner clone; commits and pushes plan
  local r=$1
  shift
  (cd "$T/seed-$r" && eval "$*" && git add -A && git commit -qm step --allow-empty && git push -q "$T/$r.git" plan)
}
prompt() { mkdir -p "prompts/$1" && printf 'Session: demo\n' >"prompts/$1/$2.md"; }
marker() { mkdir -p "go/$1" && : >"go/$1/$2"; }

new_repo alpha
new_repo beta

# --- helpers -----------------------------------------------------------------------------
fail=0 out=""
once() { out=$("$TOOL" --once 2>&1); }
ok() { echo "ok   $1"; }
bad() {
  echo "FAIL $1"
  printf '%s\n' "--- output:" "$out" "--- calls:" "$(cat "$T/calls.log" 2>/dev/null)" | sed 's/^/     | /'
  fail=1
}
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }
# calls "alpha|2 --date D --detached": whole-line matches; calls "alpha|2 " (trailing space):
# every call for that repo and N, whatever the arguments.
calls() {
  if [[ $1 == *" " ]]; then
    awk -v p="$1" 'index($0, p) == 1' "$T/calls.log" 2>/dev/null | wc -l
  else
    grep -cxF -- "$1" "$T/calls.log" 2>/dev/null || true
  fi
}
state() { cat "$XDG_STATE_HOME/session-autostart/$1/$TODAY/$2" 2>/dev/null; }
has() { grep -qF -- "$1" <<<"$out"; }

# --- the repos file ------------------------------------------------------------------------
out=$("$TOOL" --once 2>&1)
check "no repos file: idle, says how to add one" 'has "idle: no repos file $REPOS_FILE (add a repo: install.sh <repo>)"'
out=$("$TOOL" --add-repo "$T/alpha" 2>&1) && out+=$("$TOOL" --add-repo "$T/beta/" 2>&1)
check "--add-repo creates the file and adds absolute paths" \
  'has "added $T/alpha to $REPOS_FILE" && [ "$(grep -v "^#" "$REPOS_FILE")" = "$T/alpha"$'"'"'\n'"'"'"$T/beta" ]'
out=$(cd "$T" && "$TOOL" --add-repo ./alpha 2>&1)
check "--add-repo again: already listed, file unchanged" 'has "already listed: $T/alpha" && [ "$(grep -vc "^#" "$REPOS_FILE")" = 2 ]'
mkdir -p "$T/other" && git init -q "$T/other/beta"
out=$("$TOOL" --add-repo "$T/other/beta" 2>&1)
rc=$?
check "--add-repo refuses a repo without start.sh" '((rc != 0)) && has "no executable scripts/session/start.sh"'
mkdir -p "$T/other/beta/scripts/session" && cp "$T/start.sh" "$T/other/beta/scripts/session/" && chmod +x "$T/other/beta/scripts/session/start.sh"
out=$("$TOOL" --add-repo "$T/other/beta" 2>&1)
rc=$?
check "--add-repo refuses a second repo with the same folder name" '((rc != 0)) && has "has the same name" && [ "$(grep -vc "^#" "$REPOS_FILE")" = 2 ]'
# --pending (add-project.sh, before the kit's PR is merged): start.sh may be missing, the rest is checked.
PEND_FILE="$T/repos-pending"
mkdir -p "$T/pend" && git init -q "$T/pend/gamma-pending"
out=$(SESSION_AUTOSTART_REPOS_FILE="$PEND_FILE" "$TOOL" --init-repos 2>&1)
check "--init-repos creates a repos file with no repos" 'has "created $PEND_FILE" && [ "$(grep -vc "^#" "$PEND_FILE")" = 0 ]'
out=$(SESSION_AUTOSTART_REPOS_FILE="$PEND_FILE" "$TOOL" --init-repos 2>&1)
check "--init-repos again: leaves the file as it is" 'has "repos file exists: $PEND_FILE"'
out=$(SESSION_AUTOSTART_REPOS_FILE="$PEND_FILE" "$TOOL" --add-repo "$T/pend/gamma-pending" --pending 2>&1)
rc=$?
check "--add-repo --pending: adds a repo without start.sh, with a note" \
  '((rc == 0)) && has "added $T/pend/gamma-pending" && has "no scripts/session/start.sh yet" && [ "$(grep -v "^#" "$PEND_FILE")" = "$T/pend/gamma-pending" ]'
out=$(SESSION_AUTOSTART_REPOS_FILE="$PEND_FILE" "$TOOL" --add-repo "$T/pend/gamma-pending" --pending 2>&1)
check "--add-repo --pending again: already listed" 'has "already listed: $T/pend/gamma-pending" && [ "$(grep -vc "^#" "$PEND_FILE")" = 1 ]'
git -C "$T/pend/gamma-pending" commit -q --allow-empty -m init
git -C "$T/pend/gamma-pending" worktree add -q -b wt-pend "$T/pend/wt-pend"
out=$(SESSION_AUTOSTART_REPOS_FILE="$PEND_FILE" "$TOOL" --add-repo "$T/pend/wt-pend" --pending 2>&1)
rc=$?
check "--add-repo --pending still refuses a session worktree" '((rc != 0)) && has "a session worktree"'
out=$(SESSION_AUTOSTART_REPOS_FILE="$PEND_FILE" "$TOOL" --add-repo "$T/pend" --pending 2>&1)
rc=$?
check "--add-repo --pending still refuses a folder that is not a git checkout" '((rc != 0)) && has "not a git checkout"'
out=$("$TOOL" --add-repo "$T/pend/gamma-pending" --bogus 2>&1)
rc=$?
check "--add-repo with an unknown third argument: usage" '((rc == 2)) && has "usage:"'
out=$(SESSION_AUTOSTART_REPOS="$T/alpha" "$TOOL" --once 2>&1)
check "SESSION_AUTOSTART_REPOS (old setting) is reported as no longer read" 'has "SESSION_AUTOSTART_REPOS is no longer read"'

# --- cases -------------------------------------------------------------------------------
plan alpha "prompt $TODAY 2 && marker $TODAY 2"
once
check "marker for today starts once" \
  '[ "$(calls "alpha|2 --date $TODAY --detached")" = 1 ] && has "released alpha $TODAY 2" && has "started alpha $TODAY 2: started s2 (x) detached"'
check "state file says started" '[[ $(state alpha 2) == "started "* ]]'
once
once
check "... and only once across loops, silent when idle" '[ "$(calls "alpha|2 ")" = 1 ] && [ -z "$out" ]'

plan alpha "prompt $YESTERDAY 3 && marker $YESTERDAY 3 && prompt $TOMORROW 3 && marker $TOMORROW 3 && prompt $TODAY 3"
once
check "markers for other dates are ignored (prompt for today alone is not a release)" \
  '[ "$(calls "alpha|3 ")" = 0 ] && [ -z "$out" ]'

plan alpha "marker $TODAY 4"
once
check "marker without a prompt: not started, logged" \
  '[ "$(calls "alpha|4 ")" = 0 ] && has "ignored alpha $TODAY 4: no prompt at prompts/$TODAY/4.md"'
once
check "... and logged only once" '[ "$(calls "alpha|4 ")" = 0 ] && [ -z "$out" ]'
plan alpha "prompt $TODAY 4"
once
check "... the prompt arriving later releases it" '[ "$(calls "alpha|4 --date $TODAY --detached")" = 1 ]'

: >"$T/tmux/s5-1"
plan alpha "prompt $TODAY 5.1 && marker $TODAY 5.1"
once
check "existing tmux s5-1 (dotted N): skipped, start.sh not run" \
  '[ "$(calls "alpha|5.1 ")" = 0 ] && has "skipped alpha $TODAY 5.1: tmux s5-1 exists" && [[ $(state alpha 5.1) == "skipped "* ]]'
rm -f "$T/tmux/s5-1"
once
check "... and not started later when s5-1 is gone (one attempt per marker)" '[ "$(calls "alpha|5.1 ")" = 0 ] && [ -z "$out" ]'

: >"$T/fail-6"
plan alpha "prompt $TODAY 6 && marker $TODAY 6"
once
check "failing start.sh: recorded as failed with its last output line" \
  '[ "$(calls "alpha|6 ")" = 1 ] && has "failed alpha $TODAY 6: start.sh: no prompt at plan:prompts/x/6.md (exit 1" && [[ $(state alpha 6) == "failed "*"start.sh: no prompt at plan:prompts/x/6.md" ]]'
rm -f "$T/fail-6"
once
check "... and not retried" '[ "$(calls "alpha|6 ")" = 1 ] && [ -z "$out" ]'
check "... its output is kept next to the state" \
  'grep -q "npm warn something" "$XDG_STATE_HOME/session-autostart/alpha/$TODAY/6-output.log"'

plan alpha "prompt $TODAY 7 && marker $TODAY 7"
plan alpha "git rm -q go/$TODAY/7"
once
check "marker removed before pickup: nothing happens" '[ "$(calls "alpha|7 ")" = 0 ] && [ -z "$out" ] && [ -z "$(state alpha 7)" ]'

# Hostile marker names. Each would create $T/PWNED-* (or run a command) if it ever reached
# a shell or a command line; ../x is crafted as a raw tree object because git refuses it.
hostile=('a b' '$(touch PWNED-1)' '`touch PWNED-2`' '2;touch PWNED-3' '-rf' '2.' '.2' '2..1' 'x_y' $'2\ntouch PWNED-4' '*')
plan alpha "for h in \"\${hostile[@]}\"; do prompt $TODAY \"\$h\"; marker $TODAY \"\$h\"; done; mkdir -p go/$TODAY/sub && : >go/$TODAY/sub/9"
(
  cd "$T/seed-alpha"
  e=$(git hash-object -w --stdin </dev/null)
  # tree object bytes: "<mode> <name>\0<20-byte sha>" per entry, entries sorted by name
  craft() { python3 -c 'import sys
out=b""
for mode,name,sha in sorted(zip(*[iter(sys.argv[1:])]*3), key=lambda t:t[1]):
    out+=mode.encode()+b" "+name.encode()+b"\0"+bytes.fromhex(sha)
sys.stdout.buffer.write(out)' "$@"; }
  day=$(craft 100644 '../x' "$e" | git hash-object -w -t tree --literally --stdin)
  go=$(craft 40000 "$TODAY" "$day" | git hash-object -w -t tree --literally --stdin)
  root=$(git ls-tree HEAD | grep -v $'\tgo$' | git mktree)
  root=$( { git ls-tree "$root"; printf '040000 tree %s\tgo\n' "$go"; } | git mktree)
  c=$(git commit-tree "$root" -p HEAD -m hostile) && git push -q "$T/alpha.git" "$c:refs/heads/plan-hostile"
)
: >"$T/calls.log"
: >"$T/tmux.log"
out=$(cd "$T/alpha" && "$TOOL" --once 2>&1) # cwd inside a repo, where PWNED would land
check "hostile marker names: each one logged as invalid (${#hostile[@]} names + a subdirectory)" \
  '[ "$(grep -c "^ignored alpha $TODAY: invalid marker name go/$TODAY/" <<<"$out")" = $((${#hostile[@]} + 1)) ] && has "go/$TODAY/\$(touch PWNED-1)" && has "go/$TODAY/2?touch PWNED-4" && has "go/$TODAY/sub"'
once
check "hostile marker names: logged once, the next round is silent" '[ -z "$out" ]'
check "hostile marker names: start.sh never called" '[ ! -s "$T/calls.log" ]'
check "... no tmux call with them (every target is a valid s<N>)" \
  '! grep -vE "^tmux has-session -t =s[A-Za-z0-9]+(-[A-Za-z0-9]+)*$" "$T/tmux.log"'
check "... nothing they name was executed" '[ -z "$(find "$T" -name "PWNED*" -print -quit)" ]'
out=$(git -C "$T/alpha" fetch -q origin +refs/heads/plan-hostile:refs/remotes/origin/plan 2>&1 &&
  git -C "$T/alpha" ls-tree -r --name-only refs/remotes/origin/plan go/)
check "crafted tree really holds go/$TODAY/../x" 'has "go/$TODAY/../x"'
git -C "$T/alpha.git" update-ref refs/heads/plan refs/heads/plan-hostile
# Point alpha's plan at the crafted tree for one round: the tool must ignore ../x.
: >"$T/calls.log"
once
check "... ../x ignored and logged, start.sh never called" '[ ! -s "$T/calls.log" ] && has "invalid marker name go/$TODAY/../x"'

# Restore the normal plan for the rest.
git -C "$T/seed-alpha" push -q -f "$T/alpha.git" plan:plan
plan beta "prompt $TODAY 8 && marker $TODAY 8"
plan alpha "prompt $TODAY 8 && marker $TODAY 8"
: >"$T/calls.log"
once
check "two repos: each starts its own marker, from its own checkout" \
  '[ "$(calls "alpha|8 --date $TODAY --detached")" = 1 ] && [ "$(calls "beta|8 --date $TODAY --detached")" = 1 ] && has "started beta $TODAY 8"'

# tmux names are shared by every repo: the same N in a second repo finds s<N> and is skipped.
cat >"$T/hook-23" <<'EOF2'
: >"$STUB_DIR/tmux/s23"
EOF2
plan alpha "prompt $TODAY 23 && marker $TODAY 23"
plan beta "prompt $TODAY 23 && marker $TODAY 23"
: >"$T/calls.log"
once
rm -f "$T/hook-23" "$T/tmux/s23"
check "two repos, same N: the first starts, the second is skipped (tmux s23 is taken)" \
  '[ "$(calls "alpha|23 --date $TODAY --detached")" = 1 ] && [ "$(calls "beta|23 ")" = 0 ] && has "skipped beta $TODAY 23: tmux s23 exists"'

# Pruning: date dirs older than 7 days go, recent ones stay.
OLD=$(TZ=UTC date -d "$TODAY -8 days" +%F)
RECENT=$(TZ=UTC date -d "$TODAY -3 days" +%F)
mkdir -p "$XDG_STATE_HOME/session-autostart/alpha/$OLD" "$XDG_STATE_HOME/session-autostart/alpha/$RECENT"
once
check "state older than 7 days is pruned, newer kept" \
  '[ ! -e "$XDG_STATE_HOME/session-autostart/alpha/$OLD" ] && [ -d "$XDG_STATE_HOME/session-autostart/alpha/$RECENT" ]'

# The real loop: a new marker starts once over several rounds; a broken origin logs once.
plan alpha "prompt $TODAY 9 && marker $TODAY 9"
git -C "$T/beta" remote set-url origin "$T/missing.git"
: >"$T/calls.log"
wait_for() { # pattern [seconds]: until loop.out holds the pattern (polls; no fixed sleeps)
  local end=$((SECONDS + ${2:-30}))
  until grep -qF -- "$1" "$T/loop.out" 2>/dev/null; do
    ((SECONDS < end)) || return 1
    sleep 0.2
  done
}
# Let about n more rounds pass. The checks after it hold for any number of rounds, so
# a slow machine only means fewer rounds, never a false result.
rounds() { sleep "$(($1 + 1))"; }
SESSION_AUTOSTART_INTERVAL=1 "$TOOL" >"$T/loop.out" 2>&1 &
pid=$!
wait_for "started alpha $TODAY 9" && wait_for "failed beta: fetch of plan"
rounds 3 # beta keeps failing for 3 more rounds
git -C "$T/beta" remote set-url origin "$T/beta.git"
wait_for "recovered beta: plan fetched"
rounds 2
kill "$pid" 2>/dev/null
wait "$pid" 2>/dev/null
out=$(cat "$T/loop.out")
check "loop: marker 9 started once over several rounds" '[ "$(calls "alpha|9 ")" = 1 ] && has "watching "'
check "loop: failed fetch logged once per failure streak" '[ "$(grep -c "failed beta: fetch of plan" "$T/loop.out")" = 1 ]'
check "loop: ... and its recovery logged" 'has "recovered beta: plan fetched"'

# Multi-repo: a repo added to the file while the service runs is picked up, no restart.
new_repo gamma
plan gamma "prompt $TODAY 22 && marker $TODAY 22"
printf '%s\n' "$T/alpha" >"$T/repos-loop"
: >"$T/calls.log"
SESSION_AUTOSTART_REPOS_FILE="$T/repos-loop" SESSION_AUTOSTART_INTERVAL=1 "$TOOL" >"$T/loop.out" 2>&1 &
pid=$!
wait_for "repos: $T/alpha"
rounds 1
SESSION_AUTOSTART_REPOS_FILE="$T/repos-loop" "$TOOL" --add-repo "$T/gamma" >/dev/null
wait_for "started gamma $TODAY 22"
rounds 1
kill "$pid" 2>/dev/null
wait "$pid" 2>/dev/null
out=$(cat "$T/loop.out")
check "loop: a repo added to the repos file is picked up without a restart, and the new list logged" \
  '[ "$(calls "gamma|22 --date $TODAY --detached")" = 1 ] && has "repos: $T/alpha $T/gamma" && [ "$(grep -c "^repos: " "$T/loop.out")" = 2 ]'

# A marker removed while an earlier start in the same round is still running: not started.
cat >"$T/hook-11" <<EOF
cd "$T/seed-alpha" && git rm -q "go/$TODAY/12" && git commit -qm cancel-12 && git push -q "$T/alpha.git" plan
EOF
plan alpha "prompt $TODAY 11 && marker $TODAY 11 && prompt $TODAY 12 && marker $TODAY 12"
: >"$T/calls.log"
once
rm -f "$T/hook-11"
check "marker removed during an earlier start of the same round: not started" \
  '[ "$(calls "alpha|11 --date $TODAY --detached")" = 1 ] && [ "$(calls "alpha|12 ")" = 0 ] && ! has "alpha $TODAY 12" && [ -z "$(state alpha 12)" ]'

# A start that hangs is cut off by the timeout and recorded as failed.
: >"$T/slow-13"
plan alpha "prompt $TODAY 13 && marker $TODAY 13"
out=$(SESSION_AUTOSTART_START_TIMEOUT=1 "$TOOL" --once 2>&1)
rm -f "$T/slow-13"
check "hanging start.sh: timed out, recorded as failed" \
  'has "failed alpha $TODAY 13: timed out after 1s" && [[ $(state alpha 13) == "failed "*"timed out after 1s"* ]]'
once
check "... and not retried" '[ "$(calls "alpha|13 ")" = 1 ] && [ -z "$out" ]'

# A crash mid-start leaves "starting": reported once as interrupted, never attempted again.
plan alpha "prompt $TODAY 14 && marker $TODAY 14"
printf 'starting 2026-01-01T00:00:00+02:00\n' >"$XDG_STATE_HOME/session-autostart/alpha/$TODAY/14"
: >"$T/calls.log"
once
check "interrupted start (state 'starting'): reported, start.sh not run" \
  '[ ! -s "$T/calls.log" ] && has "failed alpha $TODAY 14: interrupted" && [[ $(state alpha 14) == "failed "*interrupted* ]]'
once
check "... and reported only once" '[ ! -s "$T/calls.log" ] && [ -z "$out" ]'

# State that can't be written: nothing is started (no record = no one-attempt guarantee).
# chmod a-w does not stop root, so as root this case can't be set up.
if [ "$(id -u)" = 0 ]; then
  echo "skipped: running as root (unwritable state: root can write a chmod a-w folder)"
else
  plan beta "prompt $TODAY 15 && marker $TODAY 15"
  chmod a-w "$XDG_STATE_HOME/session-autostart/beta/$TODAY"
  once
  chmod u+w "$XDG_STATE_HOME/session-autostart/beta/$TODAY"
  check "unwritable state: start.sh not run, logged" \
    '[ "$(calls "beta|15 ")" = 0 ] && has "failed beta: cannot write state in"'
  once
  check "... and started once the state is writable again" \
    '[ "$(calls "beta|15 --date $TODAY --detached")" = 1 ]'
fi

# Misconfiguration.
out=$(SESSION_AUTOSTART_INTERVAL=0 "$TOOL" --once 2>&1)
rc=$?
check "invalid interval refused" '((rc == 2))'
git -C "$T/alpha" worktree add -q "$T/alpha-wt" -b s/wt origin/main
printf '%s\n' "$T/alpha-wt" >"$T/repos-wt"
out=$(SESSION_AUTOSTART_REPOS_FILE="$T/repos-wt" "$TOOL" --once 2>&1)
check "a session worktree as repo is refused" 'has "is unusable: a session worktree, not the main checkout" && [ "$(calls "alpha-wt ")" = 0 ]'

: >"$T/calls.log"
plan alpha "prompt $TODAY 16 && marker $TODAY 16"
before=$(find "$XDG_STATE_HOME" -type f | sort | xargs cat | sha1sum)
out=$("$TOOL" --check 2>&1)
check "--check lists repos, markers and states" \
  'has "repo $T/alpha" && has "go/$TODAY/2: started " && has "go/$TODAY/6: failed " && has "go/$TODAY/5.1: skipped " && has "go/$TODAY/16: pending: starts at the next round" && has "tmux    "'
check "--check starts nothing and writes no state" \
  '[ ! -s "$T/calls.log" ] && [ "$(find "$XDG_STATE_HOME" -type f | sort | xargs cat | sha1sum)" = "$before" ]'
mkdir -p "$XDG_CONFIG_HOME/systemd/user"
printf '%s\n' "$T/beta" >"$T/repos-beta"
printf '[Service]\nEnvironment="PATH=%s"\nEnvironment="SESSION_AUTOSTART_REPOS_FILE=%s"\n' "$PATH" "$T/repos-beta" \
  >"$XDG_CONFIG_HOME/systemd/user/session-autostart.service"
out=$("$TOOL" --check 2>&1)
check "--check without settings in the shell reads the installed unit's" \
  'has "repo $T/beta" && ! has "repo $T/alpha" && has "service PATH: $T/bin:"'
rm -rf "$XDG_CONFIG_HOME/systemd"

# Per-repo settings from scripts/session/config.sh (read as text, never sourced).
# Kiritimati is UTC+14 and Pago Pago UTC-11, so their dates always differ.
KIRI_DAY=$(TZ=Pacific/Kiritimati date +%F)
PAGO_DAY=$(TZ=Pacific/Pago_Pago date +%F)
new_repo kiri 'SESSIONS_TZ=Pacific/Kiritimati'
new_repo pago "SESSIONS_TZ='Pacific/Pago_Pago'
SESSIONS_REMOTE=upstream" upstream
new_repo evil 'SESSIONS_TZ=$(touch PWNED-5)'
new_repo badtz 'SESSIONS_TZ=Mars/Olympus'
for r in kiri pago; do plan $r "prompt $KIRI_DAY 21 && marker $KIRI_DAY 21 && prompt $PAGO_DAY 21 && marker $PAGO_DAY 21"; done
for r in evil badtz; do plan $r "prompt $TODAY 21 && marker $TODAY 21"; done
# Also: comments, a blank line, surrounding spaces and a leading ~ (HOME=$T below).
printf '# comment\n\n  %s  \n~/pago\n%s\n%s\n' "$T/kiri" "$T/evil" "$T/badtz" >"$T/repos-conf"
: >"$T/calls.log"
out=$(cd "$T/evil" && HOME=$T SESSION_AUTOSTART_REPOS_FILE="$T/repos-conf" "$TOOL" --once 2>&1)
check "SESSIONS_TZ: each repo starts only the marker for its own today" \
  '[ "$(calls "kiri|21 --date $KIRI_DAY --detached")" = 1 ] && [ "$(calls "pago|21 --date $PAGO_DAY --detached")" = 1 ] && [ "$(grep -c "|21 " "$T/calls.log")" = 2 ]'
check "SESSIONS_REMOTE: plan is fetched from that remote" \
  'has "started pago $PAGO_DAY 21" && git -C "$T/pago" rev-parse -q --verify refs/remotes/upstream/plan >/dev/null'
check "repos file: comments, blank lines, spaces and a leading ~ handled" 'has "started kiri $KIRI_DAY 21" && ! has "#"'
check "a config.sh value that is not plain: repo refused, nothing run" \
  'has "failed evil: repo $T/evil is unusable: SESSIONS_TZ in scripts/session/config.sh is not a plain value" && [ "$(calls "evil|21 ")" = 0 ] && [ -z "$(find "$T" -name "PWNED*" -print -quit)" ]'
check "an unknown SESSIONS_TZ: repo refused (it would silently mean UTC)" \
  'has "SESSIONS_TZ=Mars/Olympus is not a known time zone" && [ "$(calls "badtz|21 ")" = 0 ]'
out=$(HOME=$T SESSION_AUTOSTART_REPOS_FILE="$T/repos-conf" "$TOOL" --check 2>&1)
check "--check shows each repo's own day and remote" \
  'has "today (Pacific/Kiritimati): $KIRI_DAY" && has "upstream/plan: fetched" && has "go/$PAGO_DAY/21: started " && has "unusable: SESSIONS_TZ=Mars/Olympus"'

# install.sh --print-unit (prints only; installs nothing).
out=$(SESSION_AUTOSTART_PATH='/opt/a%b:/usr/bin' SESSION_AUTOSTART_INTERVAL=45 "$HERE/install.sh" --print-unit 2>&1)
check "unit: % doubled, settings written, KillMode=process" \
  'has "Environment=\"PATH=/opt/a%%b:/usr/bin\"" && has "Environment=\"SESSION_AUTOSTART_INTERVAL=45\"" && has "KillMode=process"'
out=$(SESSION_AUTOSTART_REPOS_FILE='/a "b' "$HERE/install.sh" --print-unit 2>&1)
rc=$?
check "unit: a quote in a setting is refused" '((rc != 0)) && has "must not contain quotes"'
out=$(SESSION_AUTOSTART_INTERVAL=abc "$HERE/install.sh" --print-unit 2>&1)
rc=$?
check "unit: an invalid interval is refused" '((rc != 0)) && has "SESSION_AUTOSTART_INTERVAL"'

out=$(SESSION_AUTOSTART_REPOS="$T/alpha" "$HERE/install.sh" --print-unit 2>&1)
rc=$?
check "install.sh: the old SESSION_AUTOSTART_REPOS is refused, with the command to use instead" \
  '((rc != 0)) && has "./install.sh $T/alpha"'
odd="$T/odd%dir\$HOME/session-autostart"
mkdir -p "$odd" && cp "$HERE"/*.sh "$odd/"
out=$(SESSION_AUTOSTART_REPOS_FILE=/x/repos "$odd/install.sh" --print-unit 2>&1)
check "unit: ExecStart is this folder, with % and \$ escaped; the repos file setting written" \
  'has "ExecStart=\"$T/odd%%dir\$\$HOME/session-autostart/session-autostart.sh\"" && has "Environment=\"SESSION_AUTOSTART_REPOS_FILE=/x/repos\""'
odd="$T/odd\"dir"
mkdir -p "$odd" && cp "$HERE"/*.sh "$odd/"
out=$("$odd/install.sh" --print-unit 2>&1)
rc=$?
check "unit: a folder path with a quote is refused" '((rc != 0)) && has "must not contain quotes"'

((fail)) && echo "test.sh: FAILED" || echo "test.sh: all passed"
exit $fail
