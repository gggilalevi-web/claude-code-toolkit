#!/usr/bin/env bash
# Self-test, no network and no tmux needed. Exit 1 on any failure.
#   1. should_retry.py against the sample screens in fixtures/
#   2. health.py against a fake curl (reachable / timeout / 529 / status-page incidents)
#   3. the per-pane backoff schedule (lib.sh) with a fake clock, fake typing and fake curl
set -u
HERE="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
cd "$HERE"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
fail=0
ok()  { echo "ok   $*"; }
bad() { echo "FAIL $*"; fail=1; }

echo "== screens (should_retry.py)"
expect() { # file yes|no
  if python3 should_retry.py < "fixtures/$1" 2>"$TMP/reason"; then got=yes; else got=no; fi
  if [ "$got" = "$2" ]; then ok "$1 -> $got ($(cat "$TMP/reason"))"
  else bad "$1 -> $got, expected $2 ($(cat "$TMP/reason"))"; fi
}
expect idle-after-connection-lost.txt yes
expect idle-with-placeholder.txt yes
expect idle-after-overloaded.txt yes
expect retrying-already.txt no
expect user-is-typing.txt no
expect auth-error.txt no
expect working.txt no
expect plain-shell.txt no
expect real-labelled-box.txt yes

expect_working() { # file yes|no
  if python3 should_retry.py --working < "fixtures/$1" 2>/dev/null; then got=yes; else got=no; fi
  if [ "$got" = "$2" ]; then ok "--working $1 -> $got"; else bad "--working $1 -> $got, expected $2"; fi
}
expect_working retrying-already.txt yes
expect_working working.txt yes
expect_working idle-after-connection-lost.txt no
expect_working plain-shell.txt no

# Fake curl: the API probe answers per $MOCK_API (an HTTP code, "timeout" or "refused");
# the status page returns the file $MOCK_STATUS, or fails when it is "fail".
mkdir -p "$TMP/bin"
cat > "$TMP/bin/curl" <<'EOF'
#!/usr/bin/env bash
case " $* " in
  *" -w "*)
    case "$MOCK_API" in
      timeout) printf 000; exit 28 ;;
      refused) printf 000; exit 7 ;;
      *) printf '%s' "$MOCK_API"; exit 0 ;;
    esac ;;
  *)
    [ "$MOCK_STATUS" = fail ] && exit 6
    cat "$MOCK_STATUS" ;;
esac
EOF
chmod +x "$TMP/bin/curl"
export PATH="$TMP/bin:$PATH"

echo "== health check (health.py, fake curl)"
expect_health() { # api status-fixture up|down
  local out got
  out=$(MOCK_API=$1 MOCK_STATUS=$2 python3 health.py) && got=up || got=down
  if [ "$got" = "$3" ]; then ok "api=$1 status=$(basename "$2") -> $out"
  else bad "api=$1 status=$(basename "$2") -> $out, expected $3"; fi
}
S=fixtures/status
expect_health 405     $S/operational.json up
expect_health 401     $S/operational.json up
expect_health timeout $S/operational.json down
expect_health refused $S/operational.json down
expect_health 529     $S/operational.json down
expect_health 503     $S/operational.json down
expect_health 405     $S/api-major-incident.json down
expect_health 405     $S/claude-code-critical-incident.json down
expect_health 405     $S/api-major-outage-component.json down
expect_health 405     $S/other-component-incident.json up
expect_health 405     $S/api-minor-incident.json up
expect_health 405     fail up

echo "== backoff (lib.sh, fake clock and typing)"
export STATE_DIR="$TMP/state" LOG="$TMP/test.log"
unset CLAUDE_RETRY_BACKOFF CLAUDE_RETRY_INTERVAL
# shellcheck source=lib.sh
. "$HERE/lib.sh"
T=0
fakes() {
  now() { echo "$T"; }
  send_try_again() { echo "$T" >> "$TMP/typed.$1"; }
}
fakes
typed() { tr "\n" " " 2>/dev/null < "$TMP/typed.$1" | sed 's/ $//'; }
MOCK_STATUS=$S/operational.json MOCK_API=405
export MOCK_STATUS MOCK_API
step() { # time decision - one watcher loop for pane p1
  T=$1; HEALTH=""; handle_pane p1 "test (p1)" "$2"
}
check() { # description expected-typed-times
  local got; got=$(typed p1)
  if [ "$got" = "$2" ]; then ok "$1 (typed at: ${got:-none})"; else bad "$1: typed at '${got}', expected '$2'"; fi
}
step 1000 yes;     check "error first seen: nothing typed yet" ""
step 1059 yes;     check "59 s later: still waiting" ""
step 1060 yes;     check "60 s after first seen: retry 1" "1060"
step 1120 working; check "retry running: episode kept" "1060"
step 1179 yes;     check "179 s: retry 2 not due yet" "1060"
step 1180 yes;     check "180 s: retry 2" "1060 1180"
step 1599 yes;     check "599 s: retry 3 not due yet" "1060 1180"
step 1600 yes;     check "600 s: retry 3" "1060 1180 1600"
step 1660 yes;     check "after the 3rd failed retry: hands off" "1060 1180 1600"
step 9999 yes;     check "still hands off much later" "1060 1180 1600"
n=$(grep -c "leaving it to you" "$LOG"); [ "$n" = 1 ] && ok "\"leaving it to you\" logged once" || bad "\"leaving it to you\" logged $n times"
step 10059 no
[ -e "$STATE_DIR/p1.state" ] && bad "error cleared but state kept" || ok "error cleared: episode over"
step 10100 yes; step 10160 yes; check "new error: fresh schedule" "1060 1180 1600 10160"

rm -f "$TMP"/typed.* "$STATE_DIR"/*.state; : > "$LOG"
step 0 yes
MOCK_API=529 step 60 yes;     check "API down (529) when retry 1 is due: nothing typed" ""
grep -q "API down, waiting" "$LOG" && ok "\"API down, waiting\" logged" || bad "\"API down, waiting\" not logged"
MOCK_API=timeout step 120 yes; check "still down (timeout): nothing typed" ""
n=$(grep -c "API down, waiting" "$LOG"); [ "$n" = 1 ] && ok "down logged once per outage" || bad "down logged $n times"
MOCK_STATUS=$S/api-major-incident.json step 150 yes; check "status-page incident: nothing typed" ""
step 180 yes;  check "API back: retry 1 (down time not counted)" "180"
read_state p1; [ "$S_TRIES" = 1 ] && ok "only the typed retry counted (1)" || bad "retries counted: $S_TRIES"
step 299 yes;  check "retry 2 keeps its 120 s spacing" "180"
step 300 yes;  check "retry 2 at 120 s after retry 1" "180 300"

rm -f "$TMP"/typed.* "$STATE_DIR"/*.state
CLAUDE_RETRY_BACKOFF=30,90 . "$HERE/lib.sh"
fakes
for t in 0 30 60 90 120 180; do step $t yes; done
check "CLAUDE_RETRY_BACKOFF=30,90: two retries, then hands off" "30 90"

if (CLAUDE_RETRY_BACKOFF=1m,3m . "$HERE/lib.sh") 2>/dev/null; then bad "bad CLAUDE_RETRY_BACKOFF accepted"
else ok "bad CLAUDE_RETRY_BACKOFF rejected"; fi

exit $fail
