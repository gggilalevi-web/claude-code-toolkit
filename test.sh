#!/usr/bin/env bash
# Self-test for the root add-project.sh, the one-line start in the docs, and the repo's
# Markdown links.
# Offline; needs git. Runs in a scratch HOME with a PATH of stubs (gh, systemctl, tmux,
# python3, curl, jq, claude) plus every other command on PATH, and a toolkit copy whose installers are
# stubs that only record their calls. session-autostart.sh (--init-repos, --add-repo) and
# sessions-kit/install-s-command.sh are the real ones: they only write to the scratch HOME.
#   1. add-project.sh, the shared parts: --dry-run and missing requirements on a fresh server,
#      a fresh server (shared parts, then the project), a second project (shared parts
#      skipped), one shared part missing, --update-server
#   2. add-project.sh, the project: https URL, git@ URL, owner/repo, an existing clone of the
#      same repo, an existing other folder, a non-repo path, a missing path, a worktree,
#      already listed, --dry-run, bad arguments
#   3. the one-line start is the same in README.md, GETTING-STARTED.md and the skill, and
#      it works: creates ~/projects, clones the toolkit only when missing, adds the project
#   4. the script names installers that exist in this checkout
#   5. every relative link in a tracked .md file points at a file or folder that exists
# Each tool has its own test.sh; this one does not run them.
set -u
HERE="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
TMP=$(cd "$TMP" && pwd -P)
fail=0
ok() { echo "ok   $*"; }
bad() {
  echo "FAIL $*"
  fail=1
}
check() { # DESC EXPECTED ACTUAL
  if [ "$2" = "$3" ]; then ok "$1"; else
    bad "$1"
    printf '  expected: %s\n  actual:   %s\n' "$2" "$3"
  fi
}
has() { # DESC TEXT : $out contains TEXT
  case $out in *"$2"*) ok "$1" ;; *) bad "$1: no '$2' in:" && sed 's/^/    | /' <<<"$out" ;; esac
}
hasnt() { # DESC TEXT
  case $out in *"$2"*) bad "$1: unexpected '$2' in:" && sed 's/^/    | /' <<<"$out" ;; *) ok "$1" ;; esac
}

# --- a toolkit copy -----------------------------------------------------------------------
FAKE="$TMP/toolkit"
LOG="$TMP/calls"
STUBS="$TMP/stubstate" # units/<name>: that systemd user unit is "installed"
mkdir -p "$FAKE"/{sessions-kit,claude-retry,session-autostart,skills} "$STUBS/units"
cp "$HERE/add-project.sh" "$FAKE/"
cp "$HERE/session-autostart/session-autostart.sh" "$FAKE/session-autostart/"
cp "$HERE/sessions-kit/install-s-command.sh" "$HERE/sessions-kit/s.sh" "$FAKE/sessions-kit/"
stub() { # PATH BODY : a stub installer that logs "PATH ARGS" and then runs BODY
  printf '#!/usr/bin/env bash\necho "%s $*" >>"%s"\n%s\n' "$1" "$LOG" "$2" >"$FAKE/$1"
  chmod +x "$FAKE/$1"
}
stub session-autostart/install.sh "touch '$STUBS/units/session-autostart.service'; echo 'stub: session-autostart is running.'"
stub claude-retry/install.sh "touch '$STUBS/units/claude-retry.service'; echo 'stub: claude-retry is running.'"
# The kit installer: the first run in a repo "opens" a PR; later runs have nothing to change.
stub sessions-kit/install.sh '
gd=$(git -C "$1" rev-parse --absolute-git-dir) || exit 1
if [ -f "$gd/fake-kit" ]; then echo "Nothing to change in $(basename "$1")."; exit 0; fi
touch "$gd/fake-kit"
url="https://github.com/acme/$(basename "$1")/pull/1"
echo "$url" >"$gd/fake-open-pr"
echo "Committed abc1234 on sessions-kit-install, pushed, PR: $url"'

# --- a PATH of stubs and everything else ----------------------------------------------------
# Every command on this machine's PATH is linked into $BIN (first one wins, as on PATH),
# except the names the scripts check for or call as requirements: those are stubs below,
# or left out on purpose. So the scripts under test find every ordinary tool they or their
# callees (git, the real session-autostart.sh, ...) may run, and only the stubs differ.
BIN="$TMP/bin"
mkdir -p "$BIN"
STUBBED=" gh systemctl tmux python3 curl jq claude "
links=() seen=" "
IFS=: read -ra path_dirs <<<"$PATH"
for d in "${path_dirs[@]}"; do
  [ -d "$d" ] || continue
  for f in "$d"/*; do
    n=${f##*/}
    [ -f "$f" ] && [ -x "$f" ] || continue
    case "$STUBBED$seen" in *" $n "*) continue ;; esac
    seen+="$n "
    links+=("$f")
  done
done
((${#links[@]})) && ln -s "${links[@]}" "$BIN/"
for t in bash env git sed grep mkdir mktemp tee readlink dirname basename; do
  [ -e "$BIN/$t" ] || bad "this machine has no $t on PATH; the scripts need it"
done
# When a run fails with exit 127 or a "not found" error, name the missing commands.
missing_cmds() { # $out -> the commands the shell or env could not find, one line
  sed -nE -e "s/^.*: ([^ :]+): command not found\$/\1/p" \
    -e "s/^env: .([^']+).: No such file or directory\$/\1/p" \
    -e "s/^.*: line [0-9]+: ([^ :]+): No such file or directory\$/\1/p" \
    -e "s/^.*: ([^ :]+): not found\$/\1/p" <<<"$out" | sort -u | paste -sd' '
}
cat >"$BIN/systemctl" <<EOF
#!/usr/bin/env bash
echo "systemctl \$*" >>"$TMP/systemctl.log"
case "\$1 \$2" in
"--user show-environment") [ -z "\${FAKE_NO_SYSTEMD:-}" ] ;;
"--user cat") [ -f "$STUBS/units/\$3" ] ;;
*) exit 0 ;;
esac
EOF
cat >"$BIN/gh" <<EOF
#!/usr/bin/env bash
echo "gh \$*" >>"$LOG"
case \$1 in
auth) [ -z "\${FAKE_GH_LOGGED_OUT:-}" ] ;;
repo) # repo view SPEC: exists unless its name has "missing"; repo clone SPEC DIR: an empty
  # repo whose origin is SPEC (owner/repo -> https URL)
  if [ "\$2" = view ]; then [[ \$3 != *missing* ]]; exit; fi
  [ "\$2" = clone ] || exit 1
  url=\$3
  [[ \$url == */*/* || \$url == *:* ]] || url="https://github.com/\$url.git"
  git init -q "\$4" && git -C "\$4" remote add origin "\$url" ;;
pr) # pr list ...: the PR the kit stub opened, while it is "open"
  gd=\$(git rev-parse --absolute-git-dir 2>/dev/null) || exit 0
  [ ! -f "\$gd/fake-open-pr" ] || cat "\$gd/fake-open-pr" ;;
*) exit 1 ;;
esac
EOF
for t in tmux python3 curl jq claude; do printf '#!/usr/bin/env bash\nexit 0\n' >"$BIN/$t"; done
chmod +x "$BIN"/{systemctl,gh,tmux,python3,curl,jq,claude}

H="$TMP/home"
WORK="$TMP/work" # the folder add-project.sh runs in
mkdir -p "$H" "$WORK"
printf '# my rc\nalias ll="ls -l"\n' >"$H/.bashrc"
export HOME="$H" XDG_CONFIG_HOME="$H/.config" XDG_DATA_HOME="$H/.local/share" XDG_STATE_HOME="$H/.local/state"
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$TMP/gitconfig"
git config --file "$TMP/gitconfig" user.name test
git config --file "$TMP/gitconfig" user.email test@example.test
git config --file "$TMP/gitconfig" init.defaultBranch main
unset SESSION_AUTOSTART_REPOS_FILE SESSION_AUTOSTART_REPOS
REPOS="$XDG_CONFIG_HOME/session-autostart/repos"
S_FILE="$XDG_DATA_HOME/sessions-kit/s.sh"
listed() { grep -v '^#' "$REPOS" 2>/dev/null | paste -sd'|'; }

run() { # SCRIPT ARGS... (in $WORK) -> sets out, rc, calls (installer and gh calls, |-joined)
  local s=$1
  shift
  : >"$LOG"
  out=$(cd "$WORK" && PATH="$BIN" "$FAKE/$s" "$@" 2>&1) && rc=0 || rc=$?
  calls=$(sed "s|$FAKE/||g" "$LOG" | grep -vE '^gh (auth|repo view)' | paste -sd'|')
  local miss
  miss=$(missing_cmds)
  if [ -n "$miss" ] || [ "$rc" = 127 ] || [[ $out == *"(exit 127)"* ]]; then
    bad "$s $*: a command was not found (exit $rc): ${miss:-see the output below}"
    echo "  It is missing on this machine, or test.sh's stub PATH does not provide it. Output:"
    sed 's/^/    | /' <<<"$out"
  fi
}

echo "== add-project.sh: shared parts"
rc_sum=$(sha1sum "$H/.bashrc")
run add-project.sh acme/widget --dry-run
check "fresh server, --dry-run: exit 0" 0 "$rc"
check "fresh server, --dry-run: runs nothing" "" "$calls"
check "fresh server, --dry-run: prints all seven steps" 7 "$(grep -c '^==> ' <<<"$out")"
has "fresh server, --dry-run: prints the repos file step" "==> session-autostart repos file: $FAKE/session-autostart/session-autostart.sh --init-repos"
has "fresh server, --dry-run: prints the full command" "==> claude-retry: $FAKE/claude-retry/install.sh"
has "fresh server, --dry-run: prints the s command" "==> s command: $FAKE/sessions-kit/install-s-command.sh"
has "fresh server, --dry-run: prints the clone" "==> clone: gh repo clone acme/widget widget"
[ ! -e "$REPOS" ] && [ ! -e "$S_FILE" ] && [ ! -e "$WORK/widget" ] && ok "fresh server, --dry-run: writes no repos file, no s.sh, no clone" || bad "fresh server, --dry-run wrote files"
has "fresh server, --dry-run: says so in the summary" "(dry run, nothing was changed)"

rm "$BIN/tmux"
FAKE_GH_LOGGED_OUT=1 FAKE_NO_SYSTEMD=1 run add-project.sh acme/widget
check "missing requirements: exit 1" 1 "$rc"
check "missing requirements: runs no installer, no clone" "" "$calls"
[ ! -e "$WORK/widget" ] && [ ! -e "$REPOS" ] && ok "missing requirements: nothing cloned or written" || bad "missing requirements: wrote files"
has "missing requirements: names tmux" "  - tmux: install tmux"
has "missing requirements: gh not logged in" "gh is not logged in: run gh auth login"
has "missing requirements: no systemd user services" "systemd user services"
has "missing requirements: says nothing was installed" "nothing was installed"
FAKE_NO_SYSTEMD=1 run add-project.sh acme/widget --dry-run
check "missing requirement with --dry-run: exit 1 too" 1 "$rc"
FAKE_NO_SYSTEMD=1 run add-project.sh --update-server
check "missing requirement with --update-server: exit 1 too" 1 "$rc"
check "missing requirement with --update-server: runs nothing" "" "$calls"
printf '#!/usr/bin/env bash\nexit 0\n' >"$BIN/tmux" && chmod +x "$BIN/tmux"

run add-project.sh https://github.com/acme/widget
check "fresh server: exit 0" 0 "$rc"
check "fresh server: shared installers, then clone and kit" \
  "session-autostart/install.sh |claude-retry/install.sh |gh repo clone https://github.com/acme/widget widget|sessions-kit/install.sh $WORK/widget" \
  "$(sed 's/|gh pr list.*//' <<<"$calls")"
[ -f "$S_FILE" ] && ok "fresh server: s.sh copied" || bad "fresh server: s.sh not copied"
check "fresh server: .bashrc unchanged" "$rc_sum" "$(sha1sum "$H/.bashrc")"
[ ! -e "$H/.zshrc" ] && ok "fresh server: no .zshrc created" || bad "fresh server created .zshrc"
inst=$(sed -n '/^Installed now:/,/^Already there:/p' <<<"$out")
case $inst in *session-autostart*claude-retry*"s command ($S_FILE)"*"clone of github.com/acme/widget"*"PR https"*"on session-autostart's list"*) ok "fresh server: installed now: shared parts, clone, PR, list" ;; *) bad "fresh server summary: $out" ;; esac
has "fresh server: next step, merge the PR, then pull once" "merge the sessions-kit PR https://github.com/acme/widget/pull/1 (or tell the planning chat it is done: it merges on your approval word), then once: git -C $WORK/widget pull"
has "fresh server: next step, the line to add to .bashrc" "add this line to $H/.bashrc, then open a new terminal:  [ -f \"$S_FILE\" ] && . \"$S_FILE\""
has "fresh server: next step, upload the skill" "upload the planning chat's skills once"
has "fresh server: next step, the planning chat" "in the planning chat"
nx=$(sed -n '/^Next step:/,$p' <<<"$out")
case $nx in *"merge the sessions-kit PR"*"add this line"*) ok "fresh server: the merge comes first" ;; *) bad "fresh server: next step order: $nx" ;; esac

run add-project.sh git@github.com:acme/gizmo.git
check "second project: exit 0" 0 "$rc"
case $calls in "gh repo clone git@github.com:acme/gizmo.git gizmo|sessions-kit/install.sh $WORK/gizmo"*) ok "second project: no shared installer, cloned into ./gizmo" ;; *) bad "second project calls: $calls" ;; esac
check "second project: one line for the shared parts" 1 "$(grep -c '^Shared parts: already on this server (session-autostart, claude-retry, s command)$' <<<"$out")"
hasnt "second project: no shared step printed" "==> claude-retry"
hasnt "second project: no skill upload step" "upload the planning chat's skills"

rm "$STUBS/units/claude-retry.service"
run add-project.sh acme/gadget
check "one shared part missing: exit 0" 0 "$rc"
case $calls in "claude-retry/install.sh |gh repo clone acme/gadget gadget|sessions-kit/install.sh $WORK/gadget"*) ok "one shared part missing: only its installer runs" ;; *) bad "one shared part missing calls: $calls" ;; esac
has "one shared part missing: the others already there" $'Already there:\n  - session-autostart\n  - s command'
hasnt "one shared part missing: no repos file step" "==> session-autostart repos file"
check "owner/repo: the list has all three" "$WORK/widget|$WORK/gizmo|$WORK/gadget" "$(listed)"

rm "$STUBS/units/claude-retry.service"
run add-project.sh --update-server
check "--update-server, a part missing: exit 0" 0 "$rc"
has "--update-server, a part missing: installed now" $'Installed now:\n  - claude-retry\nAlready there:'
has "--update-server, a part missing: next step, add a project" "add a project: $FAKE/add-project.sh <owner>/<repo>"
has "--update-server, a part missing: next step, the skill" "upload the planning chat's skills once"
run add-project.sh --update-server --dry-run
check "--update-server --dry-run: exit 0" 0 "$rc"
check "--update-server --dry-run: runs nothing" "" "$calls"
check "--update-server --dry-run: prints the four shared steps" 4 "$(grep -c '^==> ' <<<"$out")"
run add-project.sh --update-server
check "--update-server: exit 0" 0 "$rc"
check "--update-server: every shared installer again, no project" "session-autostart/install.sh |claude-retry/install.sh " "$calls"
has "--update-server: summary for the server" "Summary for this server:"
has "--update-server: nothing installed now" $'Installed now:\n  (nothing)'
has "--update-server: session-autostart updated" "session-autostart (updated: its installer ran again)"
has "--update-server: claude-retry updated" "claude-retry (updated: its installer ran again)"
has "--update-server: s command updated" "s command (updated: its installer ran again)"
has "--update-server: the line to add to .bashrc" "add this line to $H/.bashrc"
check "--update-server: the list is unchanged" "$WORK/widget|$WORK/gizmo|$WORK/gadget" "$(listed)"

echo "[ -f \"$S_FILE\" ] && . \"$S_FILE\"" >>"$H/.bashrc"
rc_sum=$(sha1sum "$H/.bashrc")
run add-project.sh --update-server
has "s already sourced: listed as already there" "s in $H/.bashrc (it already sources s.sh)"
hasnt "s already sourced: no line to add" "add this line"
check "s already sourced: .bashrc unchanged" "$rc_sum" "$(sha1sum "$H/.bashrc")"
rm "$STUBS/units/claude-retry.service"
run add-project.sh acme/missing-repo
check "a repo GitHub does not have: exit 1" 1 "$rc"
check "a repo GitHub does not have: nothing installed or cloned" "" "$calls"
has "a repo GitHub does not have: says so" "GitHub has no repo github.com/acme/missing-repo"
[ ! -e "$WORK/missing-repo" ] && ok "a repo GitHub does not have: no folder" || bad "a repo GitHub does not have: folder created"
run add-project.sh --update-server
run add-project.sh --update-server acme/widget
check "--update-server with a project: exit 2" 2 "$rc"
check "--update-server with a project: nothing run" "" "$calls"

echo "== add-project.sh: the project"
run add-project.sh https://GitHub.com/Acme/widget.git
check "existing clone of the same repo: exit 0" 0 "$rc"
case $calls in "gh repo clone"*) bad "existing clone: cloned again: $calls" ;; *) ok "existing clone: not cloned again" ;; esac
has "existing clone: uses it" "Using the existing clone $WORK/widget"
has "existing clone: kit PR still open, already there" "sessions-kit: its PR is open, https://github.com/acme/widget/pull/1"
has "existing clone: next step still merge the PR" "merge the sessions-kit PR https://github.com/acme/widget/pull/1"
has "already listed: said so" "already listed: $WORK/widget"
has "already listed: in the already-there group" $'  - on session-autostart\'s list\nNext step:'
check "already listed: the list is unchanged" "$WORK/widget|$WORK/gizmo|$WORK/gadget" "$(listed)"

# The PR is merged and pulled: the kit is on the checkout.
rm "$(git -C "$WORK/widget" rev-parse --absolute-git-dir)/fake-open-pr"
mkdir -p "$WORK/widget/scripts/session" && printf '#!/bin/sh\n' >"$WORK/widget/scripts/session/start.sh" && chmod +x "$WORK/widget/scripts/session/start.sh"
run add-project.sh "$WORK/widget"
check "a repo path, kit merged: exit 0" 0 "$rc"
check "a repo path: kit installer only, no clone" "sessions-kit/install.sh $WORK/widget|gh pr list --head sessions-kit-install --state open --json url --jq .[0].url // empty" "$calls"
has "a repo path: kit already there" "sessions-kit (on the checkout)"
has "a repo path: already listed" "already listed: $WORK/widget"
has "a repo path: nothing installed now" $'Installed now:\n  (nothing)'
hasnt "a repo path: no merge step" "merge the sessions-kit PR"
run add-project.sh "$WORK/widget/scripts"
has "a folder inside a repo: uses the repo's top" "Using the repo's top folder: $WORK/widget"

mkdir "$WORK/other"
run add-project.sh acme/other
check "existing other folder: exit 1" 1 "$rc"
check "existing other folder: nothing run" "" "$calls"
has "existing other folder: clear message" "$WORK/other already exists and is not a clone of github.com/acme/other"
git init -q "$WORK/thing" && git -C "$WORK/thing" remote add origin https://github.com/someone/thing.git
run add-project.sh acme/thing
check "existing clone of another repo: exit 1" 1 "$rc"
has "existing clone of another repo: names its origin" "(its origin is github.com/someone/thing)"

run add-project.sh "$WORK/other"
check "non-repo path: exit 1" 1 "$rc"
check "non-repo path: nothing run" "" "$calls"
has "non-repo path: says to clone first" "exists but is not a git repo"
has "non-repo path: gives the command" "add-project.sh <owner>/<repo>"

run add-project.sh "$WORK/nope"
check "missing path: exit 1" 1 "$rc"
check "missing path: nothing run" "" "$calls"
has "missing path: says it does not exist" "$WORK/nope does not exist. Clone the project first"
has "missing path: the exact clone command" "gh repo clone <owner>/<repo> \"$WORK/nope\""
run add-project.sh nope
check "missing path without a slash: exit 1" 1 "$rc"
has "missing path without a slash: no clone attempted, clone first" "nope does not exist"

git -C "$WORK/gadget" commit -q --allow-empty -m init && git -C "$WORK/gadget" worktree add -q -b s/x "$WORK/gadget-x"
run add-project.sh "$WORK/gadget-x"
check "a worktree: exit 1" 1 "$rc"
has "a worktree: points at the main checkout" "Run: $FAKE/add-project.sh $WORK/gadget"

run add-project.sh acme/newone --dry-run
check "--dry-run: exit 0" 0 "$rc"
check "--dry-run: runs nothing" "" "$calls"
[ ! -e "$WORK/newone" ] && ok "--dry-run: clones nothing" || bad "--dry-run cloned"
check "--dry-run: the list is unchanged" "$WORK/widget|$WORK/gizmo|$WORK/gadget" "$(listed)"
has "--dry-run: prints the clone" "==> clone: gh repo clone acme/newone newone"
has "--dry-run: prints the kit" "==> sessions-kit: $FAKE/sessions-kit/install.sh $WORK/newone"
has "--dry-run: prints the list step" "==> session-autostart list: $FAKE/session-autostart/session-autostart.sh --add-repo $WORK/newone --pending"
has "--dry-run: says so in the summary" "(dry run, nothing was changed)"
has "--dry-run, shared parts there: the one line" "Shared parts: already on this server (session-autostart, claude-retry, s command)"
check "--dry-run, shared parts there: only the project steps" 3 "$(grep -c '^==> ' <<<"$out")"
run add-project.sh "$WORK/widget" --dry-run
check "--dry-run, a checkout with the kit: exit 0" 0 "$rc"
check "--dry-run, a checkout with the kit: runs nothing" "" "$calls"
hasnt "--dry-run, a checkout with the kit: no merge step" "merge the sessions-kit PR"

run add-project.sh --help
check "--help: exit 0" 0 "$rc"
check "--help: starts with the header" "add-project.sh - the one install script: run it once per project." "$(head -n 1 <<<"$out")"
check "--help: ends with the last comment line" "Run it from a normal login shell: the services get this shell's PATH." "$(tail -n 1 <<<"$out")"

for args in "" "a b" "--bogus x"; do
  # shellcheck disable=SC2086
  run add-project.sh $args
  if [ "$rc" = 2 ] && [ -z "$calls" ]; then ok "add-project.sh refused, nothing run: '$args'"; else bad "add-project.sh '$args': rc=$rc calls=$calls"; fi
done


echo "== the one-line start in the docs"
# The line a newcomer copies: the same in all three files, and it works.
LINE_RE='^ *mkdir -p ~/projects && cd ~/projects && .*add-project\.sh <owner>/<repo> *$'
lines=""
for f in README.md GETTING-STARTED.md skills/parallel-sessions/SKILL.md; do
  l=$(grep -E "$LINE_RE" "$HERE/$f" | sed -E 's/^ +//; s/ +$//' | sort -u)
  case $l in
  "") bad "$f: no one-line start (a line matching $LINE_RE)" ;;
  *$'\n'*) bad "$f: more than one different one-line start" ;;
  *) ok "$f: has the one-line start" && lines+="$l"$'\n' ;;
  esac
done
check "the one-line start is identical in the three files" 1 "$(printf '%s' "$lines" | sort -u | grep -c .)"
oneline=$(printf '%s' "$lines" | head -n 1)
# A git that "clones" the toolkit by copying the fake one; any other git call is the real git.
SHIM="$TMP/shim"
mkdir -p "$SHIM"
cat >"$SHIM/git" <<EOF
#!/usr/bin/env bash
if [ "\$1" = clone ] && [ "\$2" = https://github.com/gggilalevi-web/claude-code-toolkit.git ]; then
  echo "toolkit clone \${3:-claude-code-toolkit}" >>"$TMP/toolkit-clones"
  cp -r "$FAKE" "\${3:-claude-code-toolkit}"
  exit
fi
exec "$BIN/git" "\$@"
EOF
chmod +x "$SHIM/git"
start_line() { # OWNER/REPO: runs the line from an unrelated folder
  : >"$LOG"
  out=$(cd "$TMP" && PATH="$SHIM:$BIN" bash -c "${oneline//<owner>\/<repo>/$1}" 2>&1) && rc=0 || rc=$?
}
[ ! -e "$H/projects" ] || bad "the scratch HOME already has projects/"
start_line acme/first
check "one line, no toolkit yet: exit 0" 0 "$rc"
check "one line, no toolkit yet: clones the toolkit into ~/projects" "toolkit clone claude-code-toolkit" "$(cat "$TMP/toolkit-clones" 2>/dev/null)"
[ -x "$H/projects/claude-code-toolkit/add-project.sh" ] && ok "one line: ~/projects created, toolkit in it" || bad "one line: no ~/projects/claude-code-toolkit"
[ -d "$H/projects/first/.git" ] && ok "one line: the project cloned into ~/projects" || bad "one line: no ~/projects/first: $out"
has "one line: the project's summary" "Summary for $H/projects/first:"
start_line acme/second
check "one line, toolkit there: exit 0" 0 "$rc"
check "one line, toolkit there: not cloned again" 1 "$(grep -c . "$TMP/toolkit-clones")"
[ -d "$H/projects/second/.git" ] && ok "one line, toolkit there: the project cloned into ~/projects" || bad "one line: no ~/projects/second: $out"
start_line "acme/third --dry-run"
check "one line with --dry-run: exit 0" 0 "$rc"
[ ! -e "$H/projects/third" ] && ok "one line with --dry-run: nothing cloned" || bad "one line with --dry-run cloned"
has "one line with --dry-run: says so" "(dry run, nothing was changed)"

echo "== the real script names installers that exist"
s=add-project.sh
[ -x "$HERE/$s" ] || bad "$s is missing or not executable"
bash -n "$HERE/$s" || bad "$s: syntax error"
for t in $(grep -oE '\$HERE/[A-Za-z0-9_./-]+' "$HERE/$s" | sed 's|^\$HERE/||' | sort -u); do
  [ -x "$HERE/$t" ] && ok "$s: $t exists" || bad "$s names $t, which is missing or not executable"
done
[ ! -e "$HERE/setup-server.sh" ] && ok "no setup-server.sh: add-project.sh is the only install script" || bad "setup-server.sh is back"

echo "== Markdown links"
nlinks=0
while IFS= read -r md; do
  dir=$(dirname "$md")
  # Links outside fenced code blocks: [text](target) where target is not a URL or an anchor.
  while IFS= read -r target; do
    target=${target%%#*}
    target=${target%% *}
    [ -n "$target" ] || continue
    nlinks=$((nlinks + 1))
    [ -e "$HERE/$dir/$target" ] || bad "$md: broken link $target"
  done < <(awk '/^[[:space:]]*```/ { f = !f; next } !f' "$HERE/$md" |
    grep -oE '\]\([^)]+\)' | sed -E 's/^\]\((.*)\)$/\1/' |
    grep -vE '^(https?:|mailto:|#|<)' || true)
done < <(git -C "$HERE" ls-files --cached --others --exclude-standard '*.md')
((nlinks > 0)) && ok "checked $nlinks relative links in tracked .md files" || bad "found no links to check"

echo
if ((fail)); then
  echo "FAILED"
  exit 1
fi
echo "all passed"
