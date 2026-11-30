#!/usr/bin/env bash
# Self-test for the root setup-server.sh and add-project.sh, and the repo's Markdown links.
# Offline; needs git. Runs in a scratch HOME with a PATH of stubs (gh, systemctl, tmux,
# python3, curl, jq, claude) plus every other command on PATH, and a toolkit copy whose installers are
# stubs that only record their calls. session-autostart.sh (--init-repos, --add-repo) and
# sessions-kit/install-s-command.sh are the real ones: they only write to the scratch HOME.
#   1. setup-server.sh: first run, second run, a missing requirement, --dry-run
#   2. add-project.sh: https URL, git@ URL, owner/repo, an existing clone of the same repo,
#      an existing other folder, a non-repo path, a missing path, a worktree, setup-server
#      not run, already listed, --dry-run
#   3. the scripts name installers that exist in this checkout
#   4. every relative link in a tracked .md file points at a file or folder that exists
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
cp "$HERE/setup-server.sh" "$HERE/add-project.sh" "$FAKE/"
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
repo) # repo clone SPEC DIR: an empty repo whose origin is SPEC (owner/repo -> https URL)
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
  calls=$(sed "s|$FAKE/||g" "$LOG" | grep -v '^gh auth' | paste -sd'|')
  local miss
  miss=$(missing_cmds)
  if [ -n "$miss" ] || [ "$rc" = 127 ] || [[ $out == *"(exit 127)"* ]]; then
    bad "$s $*: a command was not found (exit $rc): ${miss:-see the output below}"
    echo "  It is missing on this machine, or test.sh's stub PATH does not provide it. Output:"
    sed 's/^/    | /' <<<"$out"
  fi
}

echo "== setup-server.sh"
rc_sum=$(sha1sum "$H/.bashrc")
run setup-server.sh --dry-run
check "--dry-run: exit 0" 0 "$rc"
check "--dry-run: runs no installer" "" "$calls"
check "--dry-run: prints all four steps" 4 "$(grep -c '^==> ' <<<"$out")"
has "--dry-run: prints the full command" "==> claude-retry: $FAKE/claude-retry/install.sh"
[ ! -e "$REPOS" ] && [ ! -e "$S_FILE" ] && ok "--dry-run: writes no repos file and no s.sh" || bad "--dry-run wrote files"
has "--dry-run: says so in the summary" "(dry run, nothing was changed)"

run setup-server.sh
check "first run: exit 0" 0 "$rc"
check "first run: the installers, in order" "session-autostart/install.sh |claude-retry/install.sh " "$calls"
[ -f "$REPOS" ] && [ -z "$(listed)" ] && ok "first run: an empty repos file" || bad "first run: no empty repos file"
[ -f "$S_FILE" ] && ok "first run: s.sh copied" || bad "first run: s.sh not copied"
check "first run: .bashrc unchanged" "$rc_sum" "$(sha1sum "$H/.bashrc")"
[ ! -e "$H/.zshrc" ] && ok "first run: no .zshrc created" || bad "first run created .zshrc"
inst=$(sed -n '/^Installed now:/,/^Already there:/p' <<<"$out")
case $inst in *session-autostart*claude-retry*"s command"*) ok "first run: summary, installed now: all three" ;; *) bad "first run summary: $out" ;; esac
has "first run: nothing already there" $'Already there:\n  (nothing)'
has "first run: next step, the line to add to .bashrc" "add this line to $H/.bashrc, then open a new terminal:  [ -f \"$S_FILE\" ] && . \"$S_FILE\""
has "first run: next step, add-project.sh" "add your first project: ./add-project.sh"
has "first run: next step, upload the skill" "upload the skill: skills/install.sh"

run setup-server.sh
check "second run: exit 0" 0 "$rc"
check "second run: the same installers again (they update)" "session-autostart/install.sh |claude-retry/install.sh " "$calls"
has "second run: nothing installed now" $'Installed now:\n  (nothing)'
has "second run: session-autostart already there, updated" "session-autostart (updated: its installer ran again)"
has "second run: claude-retry already there, updated" "claude-retry (updated: its installer ran again)"
has "second run: s command already there" "s command ($S_FILE, refreshed)"

line="[ -f \"$S_FILE\" ] && . \"$S_FILE\""
echo "$line" >>"$H/.bashrc"
rc_sum=$(sha1sum "$H/.bashrc")
run setup-server.sh
has "s already sourced: listed as already there" "s in $H/.bashrc (it already sources s.sh)"
hasnt "s already sourced: no line to add" "add this line"
check "s already sourced: .bashrc unchanged" "$rc_sum" "$(sha1sum "$H/.bashrc")"

rm "$BIN/tmux"
FAKE_GH_LOGGED_OUT=1 FAKE_NO_SYSTEMD=1 run setup-server.sh
check "missing requirements: exit 1" 1 "$rc"
check "missing requirements: runs no installer" "" "$calls"
has "missing requirements: names tmux" "  - tmux: install tmux"
has "missing requirements: gh not logged in" "gh is not logged in: run gh auth login"
has "missing requirements: no systemd user services" "systemd user services"
has "missing requirements: says nothing was installed" "nothing was installed"
FAKE_NO_SYSTEMD=1 run setup-server.sh --dry-run
check "missing requirement with --dry-run: exit 1 too" 1 "$rc"
printf '#!/usr/bin/env bash\nexit 0\n' >"$BIN/tmux" && chmod +x "$BIN/tmux"

echo "== add-project.sh"
run add-project.sh https://github.com/acme/widget
check "https URL: exit 0" 0 "$rc"
check "https URL: gh clone into the repo's name, then the kit" \
  "gh repo clone https://github.com/acme/widget widget|sessions-kit/install.sh $WORK/widget|gh pr list --head sessions-kit-install --state open --json url --jq .[0].url // empty" \
  "$(sed 's/|gh pr list.*//' <<<"$calls")|gh pr list --head sessions-kit-install --state open --json url --jq .[0].url // empty"
[ -d "$WORK/widget/.git" ] && ok "https URL: cloned into ./widget" || bad "https URL: no ./widget"
check "https URL: on session-autostart's list" "$WORK/widget" "$(listed)"
has "https URL: listed before the kit is merged (note)" "no scripts/session/start.sh yet"
has "https URL: installed now, the PR" "sessions-kit: PR https://github.com/acme/widget/pull/1"
has "https URL: next step, merge the PR" "merge the PR https://github.com/acme/widget/pull/1, then update the checkout: git -C $WORK/widget pull"
has "https URL: next step, the planning chat" "open a planning chat"
inst=$(sed -n '/^Installed now:/,/^Already there:/p' <<<"$out")
case $inst in *"clone of github.com/acme/widget"*"PR https"*"on session-autostart's list"*) ok "https URL: installed now: clone, PR, list" ;; *) bad "https URL summary: $out" ;; esac

run add-project.sh git@github.com:acme/gizmo.git
check "git@ URL: exit 0" 0 "$rc"
case $calls in "gh repo clone git@github.com:acme/gizmo.git gizmo|sessions-kit/install.sh $WORK/gizmo"*) ok "git@ URL: cloned into ./gizmo" ;; *) bad "git@ URL calls: $calls" ;; esac

run add-project.sh acme/gadget
check "owner/repo: exit 0" 0 "$rc"
case $calls in "gh repo clone acme/gadget gadget|sessions-kit/install.sh $WORK/gadget"*) ok "owner/repo: cloned into ./gadget" ;; *) bad "owner/repo calls: $calls" ;; esac
check "owner/repo: the list has all three" "$WORK/widget|$WORK/gizmo|$WORK/gadget" "$(listed)"

run add-project.sh https://GitHub.com/Acme/widget.git
check "existing clone of the same repo: exit 0" 0 "$rc"
case $calls in "gh repo clone"*) bad "existing clone: cloned again: $calls" ;; *) ok "existing clone: not cloned again" ;; esac
has "existing clone: uses it" "Using the existing clone $WORK/widget"
has "existing clone: kit PR still open, already there" "sessions-kit: its PR is open, https://github.com/acme/widget/pull/1"
has "existing clone: next step still merge the PR" "merge the PR https://github.com/acme/widget/pull/1"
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
hasnt "a repo path: no merge step" "merge the PR"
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

rm "$STUBS/units/session-autostart.service"
run add-project.sh acme/later
check "setup-server not run: exit 1" 1 "$rc"
check "setup-server not run: nothing run" "" "$calls"
has "setup-server not run: says to run it first" "setup-server.sh has not been run on this server"
[ ! -e "$WORK/later" ] && ok "setup-server not run: nothing cloned" || bad "setup-server not run: cloned"
run add-project.sh "$WORK/widget" --dry-run
check "setup-server not run, --dry-run: exit 1 too" 1 "$rc"

for args in "" "a b" "--bogus x"; do
  # shellcheck disable=SC2086
  run add-project.sh $args
  if [ "$rc" = 2 ] && [ -z "$calls" ]; then ok "add-project.sh refused, nothing run: '$args'"; else bad "add-project.sh '$args': rc=$rc calls=$calls"; fi
done
run setup-server.sh --bogus
check "setup-server.sh --bogus: exit 2" 2 "$rc"

echo "== the real scripts name installers that exist"
for s in setup-server.sh add-project.sh; do
  [ -x "$HERE/$s" ] || bad "$s is missing or not executable"
  bash -n "$HERE/$s" || bad "$s: syntax error"
  for t in $(grep -oE '\$HERE/[A-Za-z0-9_./-]+' "$HERE/$s" | sed 's|^\$HERE/||' | sort -u); do
    [ -x "$HERE/$t" ] && ok "$s: $t exists" || bad "$s names $t, which is missing or not executable"
  done
done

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
