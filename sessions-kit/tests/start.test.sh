#!/usr/bin/env bash
# Tests for kit/scripts/session/start.sh (tmux handling, --detached, refusals)
# against a throwaway repo with a local bare "origin" (main + plan branches).
# No network, no real tmux / npm / claude: stubs on PATH record what they were
# asked to do. Run by ../test.sh; alone: bash tests/start.test.sh
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
start_sh="${START_SH:-$(cd "$here/../kit/scripts/session" && pwd)/start.sh}"
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT

export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$T/gitconfig"
git config --file "$T/gitconfig" user.name test
git config --file "$T/gitconfig" user.email test@example.test
git config --file "$T/gitconfig" init.defaultBranch main
unset TMUX START_SH_IN_TMUX

D=2026-11-24
# --- fake origin ----------------------------------------------------------
git init -q --bare "$T/origin.git"
git init -q "$T/seed"
(
  cd "$T/seed"
  echo app >README.md && printf '{"dependencies":{"next":"0.0.0"}}\n' >package.json
  git add . && git commit -qm main && git push -q "$T/origin.git" HEAD:main
  git checkout -q -b s/done-one
  mkdir handoffs && printf '# Session: done-one\n- Status: done\n' >handoffs/done-one.md
  git add . && git commit -qm done && git push -q "$T/origin.git" s/done-one
  git checkout -q --orphan plan && git rm -rqf . && mkdir -p "prompts/$D"
  printf 'Session: demo-one\nhello\n' >"prompts/$D/2.md"
  printf 'Session: demo-two\nhello\n' >"prompts/$D/2.1.md"
  printf 'Session: done-one\nhello\n' >"prompts/$D/3.md"
  git add . && git commit -qm plan && git push -q "$T/origin.git" plan
)
git clone -q "$T/origin.git" "$T/proj"

# --- stubs ----------------------------------------------------------------
mkdir -p "$T/bin" "$T/tmux-sessions"
cat >"$T/bin/tmux" <<'EOF'
#!/usr/bin/env bash
# Stub tmux: sessions are files in $STUB_TMUX_DIR holding their @session value; a
# <name>.dead file marks its pane dead. STUB_DIE_ON_START=1: new panes die at once.
printf '%s\n' "$*" >>"$STUB_TMUX_DIR.log"
sess() { local t=${1#=}; echo "${t%%:*}"; }
case $1 in
has-session) [ -f "$STUB_TMUX_DIR/$(sess "$3")" ]; exit ;;
display-message) [ -e "$STUB_TMUX_DIR/$(sess "$4").dead" ] && echo 1 || echo 0 ;;
show-options) cat "$STUB_TMUX_DIR/$(sess "$4")" ;;
kill-session) rm -f "$STUB_TMUX_DIR/$(sess "$3")" "$STUB_TMUX_DIR/$(sess "$3").dead" ;;
new-session)
  s="" want=""
  while (($#)); do
    case $1 in -s) s=$2 && shift ;; @session) want=$2 && shift ;; esac
    shift
  done
  printf '%s\n' "$want" >"$STUB_TMUX_DIR/$s"
  rm -f "$STUB_TMUX_DIR/$s.dead"
  [ -z "${STUB_DIE_ON_START:-}" ] || : >"$STUB_TMUX_DIR/$s.dead"
  ;;
esac
exit 0
EOF
for c in npm npx claude; do printf '#!/bin/sh\necho "%s $*" >>"$STUB_TMUX_DIR.log"\n' "$c" >"$T/bin/$c"; done
chmod +x "$T/bin"/*
# PATH without tmux: everything in /usr/bin and /bin except tmux, plus the other stubs.
mkdir -p "$T/notmux"
for f in /usr/bin/* /bin/*; do
  b=$(basename "$f")
  [ "$b" = tmux ] || [ -e "$T/notmux/$b" ] || ln -s "$f" "$T/notmux/$b"
done
for c in npm npx claude; do ln -sf "$T/bin/$c" "$T/notmux/$c"; done
export STUB_TMUX_DIR="$T/tmux-sessions" START_SH_DETACHED_PROBE=0
export PATH="$T/bin:$PATH"

# --- helpers --------------------------------------------------------------
fail=0
out="" rc=0
run() { # args... (cwd: $cwd, default the main checkout)
  : >"$STUB_TMUX_DIR.log"
  out=$(cd "${cwd:-$T/proj}" && "$start_sh" "$@" 2>&1)
  rc=$?
}
check() { # description, then a condition as a string
  if eval "$2"; then
    echo "ok   $1"
  else
    echo "FAIL $1"
    echo "     rc=$rc"
    printf '%s\n' "$out" | sed 's/^/     | /'
    printf '%s\n' "--- tmux calls:" "$(cat "$STUB_TMUX_DIR.log")" | sed 's/^/     | /'
    fail=1
  fi
}
has() { grep -qF -- "$1" <<<"$out"; }
called() { grep -qE -- "$1" "$STUB_TMUX_DIR.log"; }
last_line() { [ "$(tail -n 1 <<<"$out")" = "$1" ]; }

# --- cases ----------------------------------------------------------------
run 2 --date "$D" --dry-run
check "without --detached, dry-run still attaches (unchanged)" \
  '((rc == 0)) && has "would run: tmux new-session -d -s s2" && has "would run: tmux attach-session -t =s2" && ! has "detached"'

TMUX=/tmp/fake,1,0 run 2 --date "$D" --dry-run
check "without --detached inside tmux, dry-run switches (unchanged)" \
  '((rc == 0)) && has "would run: tmux switch-client -t =s2"'

run 2 --date "$D" --detached --dry-run
check "--detached --dry-run prints new-session without attach" \
  '((rc == 0)) && has "would run: tmux new-session -d -s s2" && has "would start s2 (demo-one) detached" && ! has attach-session && ! has switch-client'

run 2 --date "$D" --detached
check "--detached starts s2 and exits 0 without attaching" \
  '((rc == 0)) && last_line "started s2 (demo-one) detached" && called "^new-session -d -s s2 " && ! called "attach-session|switch-client" && [ "$(cat "$STUB_TMUX_DIR/s2")" = "demo-one $D" ]'
check "--detached: the inner command does not carry --detached" \
  'called "START_SH_IN_TMUX=1 .*start\\.sh 2 --date $D" && ! called "start\\.sh 2 --date $D --detached"'

TMUX=/tmp/fake,1,0 run 2 --date "$D" --detached
check "--detached with s2 running the same session: already running, exit 0" \
  '((rc == 0)) && last_line "already running: s2 (demo-one)" && ! called "new-session|attach-session|switch-client"'

printf 'other-session 2026-11-01\n' >"$STUB_TMUX_DIR/s2"
run 2 --date "$D" --detached
check "--detached with s2 running another session: refused, non-zero" \
  '((rc != 0)) && has "tmux session s2 runs other-session 2026-11-01, not demo-one $D" && ! called new-session'
rm -f "$STUB_TMUX_DIR/s2"

run 2.1 --date "$D" --detached
check "--detached with a dotted number uses s2-1" \
  '((rc == 0)) && last_line "started s2-1 (demo-two) detached" && called "^new-session -d -s s2-1 " && called "^npm install" && called "^npx next typegen"'

run 2 --date "$D" --detached --resume
check "--detached with --resume: refused" '((rc != 0)) && has "--detached cannot be combined with --resume"'
run 2 --date "$D" --resume --detached
check "--resume with --detached (other order): refused" '((rc != 0)) && has "--detached cannot be combined with --resume"'

PATH="$T/notmux" run 2 --date "$D" --detached
check "--detached without tmux: refused with a clear message" '((rc != 0)) && has "--detached needs tmux"'

run 3 --date "$D" --detached
check "--detached on a finished session (Status: done): refused" '((rc != 0)) && has "says Status: done" && ! called new-session'

run 9 --date "$D" --detached
check "--detached without a prompt: refused" '((rc != 0)) && has "no prompt at plan:prompts/$D/9.md"'

cwd="$T/proj-demo-one" run 2 --date "$D" --detached
check "--detached from a session worktree: refused" '((rc != 0)) && has "not from a session worktree"'

run "../x" --date "$D" --detached
check "--detached with an invalid number: refused" '((rc != 0)) && has "invalid prompt number"'

printf 'demo-one %s\n' "$D" >"$STUB_TMUX_DIR/s2" && : >"$STUB_TMUX_DIR/s2.dead"
run 2 --date "$D" --detached
check "--detached with s2's Claude exited: old pane closed, started again" \
  '((rc == 0)) && called "^kill-session -t =s2$" && called "^new-session -d -s s2 " && last_line "started s2 (demo-one) detached"'

rm -f "$STUB_TMUX_DIR/s2"
STUB_DIE_ON_START=1 run 2 --date "$D" --detached
check "--detached whose pane ends right away: non-zero, not reported as started" \
  '((rc != 0)) && has "tmux session s2 ended right after it started" && ! has "started s2"'
rm -f "$STUB_TMUX_DIR/s2" "$STUB_TMUX_DIR/s2.dead"

START_SH_DETACHED_PROBE=x run 2 --date "$D" --detached
check "--detached with a bad START_SH_DETACHED_PROBE: refused" '((rc != 0)) && has "START_SH_DETACHED_PROBE"'

# Without --detached, for real (stub tmux): unchanged attach / switch behaviour.
run 2 --date "$D"
check "without --detached: creates s2, then attaches (exec tmux attach-session)" \
  '((rc == 0)) && called "^new-session -d -s s2 " && [ "$(tail -n 1 "$STUB_TMUX_DIR.log")" = "attach-session -t =s2" ] && ! has "started s2"'
run 2 --date "$D"
check "without --detached, s2 running: switching message, attaches, no new session" \
  '((rc == 0)) && has "tmux session s2 is already running; switching to it" && called "^attach-session -t =s2$" && ! called new-session'
TMUX=/tmp/fake,1,0 run 2 --date "$D"
check "without --detached inside tmux, s2 running: switch-client" \
  '((rc == 0)) && called "^switch-client -t =s2$" && ! called attach-session'
rm -f "$STUB_TMUX_DIR/s2"
TMUX=/tmp/fake,1,0 run 2 --date "$D"
check "without --detached inside tmux: creates s2, then switch-client" \
  '((rc == 0)) && called "^new-session -d -s s2 " && called "^switch-client -t =s2$"'

START_SH_IN_TMUX=1 run 2 --date "$D" --detached
check "--detached inside a session's tmux: refused" '((rc != 0)) && has "cannot run inside"'

((fail)) && echo "start.test.sh: FAILED" || echo "start.test.sh: all passed"
exit $fail
