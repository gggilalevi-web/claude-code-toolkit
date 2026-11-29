#!/usr/bin/env bash
# Self-test for the root install.sh and the repo's Markdown links. Offline; needs git.
#   1. install.sh against stub installers: which ones it calls, with which arguments, in
#      which order; --dry-run calls none; it stops at the first failure; argument errors
#   2. the real install.sh with --dry-run names the real installers and changes nothing
#   3. the real --s-command step under a scratch HOME leaves the shell rc files untouched
#   4. every relative link in a tracked .md file points at a file or folder that exists
# Each tool has its own test.sh; this one does not run them.
set -u
HERE="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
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

# --- a toolkit copy with stub installers ------------------------------------------------
FAKE="$TMP/toolkit"
LOG="$TMP/calls"
mkdir -p "$FAKE"/{sessions-kit,claude-retry,session-autostart,skills}
cp "$HERE/install.sh" "$FAKE/install.sh"
for t in sessions-kit/install.sh sessions-kit/install-s-command.sh claude-retry/install.sh \
  session-autostart/install.sh skills/install.sh; do
  cat >"$FAKE/$t" <<EOF
#!/usr/bin/env bash
echo "$t \$*" >>"$LOG"
echo "stub $t ran"
[ "\${FAIL_STUB:-}" != "$t" ] || exit 7
EOF
  chmod +x "$FAKE/$t"
done
REPO="$TMP/repo"
git init -q "$REPO"
mkdir -p "$REPO/scripts/session" && printf '#!/bin/sh\n' >"$REPO/scripts/session/start.sh" && chmod +x "$REPO/scripts/session/start.sh"
REPO=$(cd "$REPO" && pwd -P)
BARE="$TMP/bare" # a repo without the kit yet
git init -q "$BARE"
BARE=$(cd "$BARE" && pwd -P)

run_fake() { # ARGS... -> sets out, rc, calls
  : >"$LOG"
  out=$("$FAKE/install.sh" "$@" 2>&1) && rc=0 || rc=$?
  calls=$(paste -sd'|' "$LOG")
}

echo "== install.sh with stub installers"
run_fake --repo "$REPO" --all
check "--all: exit 0" 0 "$rc"
check "--all: every installer, in order, with --repo where it takes one" \
  "sessions-kit/install.sh $REPO|sessions-kit/install-s-command.sh |skills/install.sh |claude-retry/install.sh |session-autostart/install.sh $REPO" "$calls"
case $out in *"done   session-autostart"*) ok "--all: summary lists each step" ;; *) bad "--all: no summary line: $out" ;; esac

run_fake --repo "$REPO" --all
check "--all again: the same calls (each installer is idempotent; this script adds nothing)" \
  "sessions-kit/install.sh $REPO|sessions-kit/install-s-command.sh |skills/install.sh |claude-retry/install.sh |session-autostart/install.sh $REPO" "$calls"

run_fake --repo "$REPO" --all --dry-run
check "--dry-run: exit 0" 0 "$rc"
check "--dry-run: calls no installer" "" "$calls"
n=$(grep -c '^==> ' <<<"$out")
check "--dry-run: prints all five commands" 5 "$n"
case $out in *"==> session-autostart: $FAKE/session-autostart/install.sh $REPO"*) ok "--dry-run: prints the full command" ;; *) bad "--dry-run output: $out" ;; esac

run_fake --repo "$REPO"
check "--repo only: sessions-kit only" "sessions-kit/install.sh $REPO" "$calls"

run_fake --retry
check "--retry without --repo: claude-retry only" "claude-retry/install.sh " "$calls"

run_fake --repo "$REPO" --skill --s-command
check "--skill --s-command: kit, s command, skill" \
  "sessions-kit/install.sh $REPO|sessions-kit/install-s-command.sh |skills/install.sh " "$calls"

FAIL_STUB=skills/install.sh run_fake --repo "$REPO" --all
check "a failing step: its exit code" 7 "$rc"
check "a failing step: nothing after it runs" \
  "sessions-kit/install.sh $REPO|sessions-kit/install-s-command.sh |skills/install.sh " "$calls"
case $out in *"skill failed (exit 7)"*) ok "a failing step: says which one" ;; *) bad "failure message: $out" ;; esac

run_fake --repo "$BARE" --autostart
check "--autostart before the kit is on the checkout: exit 0" 0 "$rc"
check "--autostart before the kit is on the checkout: kit only" "sessions-kit/install.sh $BARE" "$calls"
case $out in *"later  session-autostart"*) ok "--autostart before the kit: says to run again later" ;; *) bad "no 'later' line: $out" ;; esac

for args in "" "--autostart" "--repo" "--repo $TMP/nope" "--repo $TMP --retry" "--bogus"; do
  # shellcheck disable=SC2086
  run_fake $args
  if [ "$rc" = 2 ] && [ -z "$calls" ]; then ok "refused, nothing run: '${args//$TMP/<tmp>}'"; else
    bad "'$args': rc=$rc calls=$calls"
  fi
done

echo "== the real install.sh, --dry-run"
before=$(git -C "$HERE" status --porcelain)
out=$("$HERE/install.sh" --repo "$REPO" --all --dry-run 2>&1) && rc=0 || rc=$?
check "real --dry-run: exit 0" 0 "$rc"
for t in sessions-kit/install.sh sessions-kit/install-s-command.sh skills/install.sh claude-retry/install.sh session-autostart/install.sh; do
  [ -x "$HERE/$t" ] || bad "$t is missing or not executable"
  case $out in *"==> "*": $HERE/$t"*) ok "real --dry-run names $t" ;; *) bad "real --dry-run does not name $t" ;; esac
done
check "real --dry-run: the toolkit checkout is unchanged" "$before" "$(git -C "$HERE" status --porcelain)"

echo "== the real --s-command step leaves shell rc files alone"
H="$TMP/home"
mkdir -p "$H"
printf '# my rc\nalias ll="ls -l"\n' >"$H/.bashrc"
printf '# my zshrc\n' >"$H/.zshrc"
sums=$(cd "$H" && sha1sum .bashrc .zshrc)
out=$(HOME="$H" XDG_DATA_HOME="$H/.local/share" "$HERE/install.sh" --s-command 2>&1) && rc=0 || rc=$?
check "--s-command: exit 0" 0 "$rc"
check "--s-command: .bashrc and .zshrc unchanged" "$sums" "$(cd "$H" && sha1sum .bashrc .zshrc)"
[ -f "$H/.local/share/sessions-kit/s.sh" ] && ok "--s-command: s.sh copied" || bad "--s-command: s.sh not copied"
case $out in *"Add this line to $H/.bashrc"*) ok "--s-command: prints the line to add" ;; *) bad "no rc line printed: $out" ;; esac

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
