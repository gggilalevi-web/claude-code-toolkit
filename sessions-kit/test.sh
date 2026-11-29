#!/usr/bin/env bash
# Self-test for sessions-kit. No network and no GitHub: throwaway repos with a local
# bare "origin", and stubs on PATH for gh, claude, npm and npx. Exit 1 on any failure.
#   1. bash -n on every script, JSON files parse
#   2. install.sh into a throwaway repo: files, CLAUDE.md, plan branch, PR call; idempotency;
#      a repo with differing files (kept, then --force); --dry-run changes nothing
#   3. start.sh --dry-run for sample prompts (with and without package.json / .env)
#   4. the `s` command and install-s-command.sh
#   5. the hooks with fake inputs (reply delivery, re-arm, block cap, "stopped listening")
#   6. stats.sh with a fake gh
#   7. tests/start.test.sh (tmux handling of start.sh)
#   8. the kit copy installed at the toolkit root (dogfood) matches the kit
# Needs: git, jq, python3, awk, GNU date.
set -u
HERE="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $*"; }
bad() {
  echo "FAIL $*"
  fail=1
}
check() { # description, condition (string), [output to show on failure]
  if eval "$2"; then ok "$1"; else
    bad "$1"
    [ -n "${3:-}" ] && printf '%s\n' "$3" | sed 's/^/     | /'
  fi
}
for c in git jq python3 awk; do command -v "$c" >/dev/null || {
  echo "test.sh needs $c"
  exit 1
}; done

export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$T/gitconfig"
git config --file "$T/gitconfig" user.name test
git config --file "$T/gitconfig" user.email test@example.test
git config --file "$T/gitconfig" init.defaultBranch main
git config --file "$T/gitconfig" advice.detachedHead false
unset TMUX START_SH_IN_TMUX CLAUDE_CODE_STOP_HOOK_BLOCK_CAP S_DEFAULT_REPO
D=2026-11-24

echo "== syntax"
while IFS= read -r f; do
  if bash -n "$f" 2>"$T/err"; then ok "bash -n ${f#"$HERE"/}"; else bad "bash -n ${f#"$HERE"/}: $(cat "$T/err")"; fi
done < <(find "$HERE" -name '*.sh' -not -path '*/node_modules/*' | sort)
while IFS= read -r f; do
  if python3 -m json.tool "$f" >/dev/null 2>"$T/err"; then ok "json ${f#"$HERE"/}"; else bad "json ${f#"$HERE"/}: $(cat "$T/err")"; fi
done < <(find "$HERE/kit" "$HERE/optional" -name '*.json' | sort)

# --- stubs -----------------------------------------------------------------
mkdir -p "$T/bin" "$T/state"
export STUB_LOG="$T/stub.log" STUB_STATE="$T/state"
cat >"$T/bin/gh" <<'EOF'
#!/usr/bin/env bash
# Stub gh. `repo view` succeeds; `api graphql ... --jq X` runs the real jq over
# $STUB_GH_PRS; `pr list --head B` answers from $STUB_STATE/pr-<B>; `pr create` records.
printf 'gh %s\n' "$*" >>"$STUB_LOG"
args=("$@")
get() { local i; for ((i = 0; i < ${#args[@]}; i++)); do [ "${args[i]}" = "$1" ] && echo "${args[i + 1]}"; done; }
case "$1 $2" in
"repo view") echo '{"name":"x"}' ;;
"pr list")
  b=$(get --head); [ -f "$STUB_STATE/pr-${b//\//_}" ] && echo 1 || echo 0 ;;
"pr create") b=$(get --head); : >"$STUB_STATE/pr-${b//\//_}"; echo "https://example.test/pr/1" ;;
"api graphql") # one page, GraphQL-shaped from the simple fixture; the first listed commit is the PR's first
  jq '{data: {repository: {pullRequests: {nodes: [.[] | {number, headRefName, baseRefName: (.baseRefName // "main"),
      createdAt, mergedAt, additions, deletions, changedFiles, commits: {nodes: [{commit: .commits[0]}]}}]}}}}' "$STUB_GH_PRS" |
    jq -r "$(get --jq)" ;;
*) exit 1 ;;
esac
EOF
for c in claude npm npx; do printf '#!/bin/sh\necho "%s $*" >>"$STUB_LOG"\n' "$c" >"$T/bin/$c"; done
chmod +x "$T/bin"/*
# A PATH without tmux, so start.sh runs claude in "this terminal" (the stub).
mkdir -p "$T/path"
for f in /usr/local/bin/* /usr/bin/* /bin/*; do
  b=$(basename "$f")
  [ "$b" = tmux ] || [ -e "$T/path/$b" ] || ln -s "$f" "$T/path/$b"
done
for c in gh claude npm npx; do ln -sf "$T/bin/$c" "$T/path/$c"; done
export PATH="$T/path"

new_origin() { # name: bare origin with main (README + a CLAUDE.md with project rules)
  git init -q --bare "$T/$1.git"
  git init -q "$T/seed-$1"
  (
    cd "$T/seed-$1"
    echo "# $1" >README.md
    printf '# Rules\n\n- Be nice.\n' >CLAUDE.md
    git add . && git commit -qm init && git push -q "$T/$1.git" HEAD:main
  )
  git -C "$T/$1.git" symbolic-ref HEAD refs/heads/main
  mkdir -p "$T/work"
  git clone -q "$T/$1.git" "$T/work/$1"
}

echo "== install.sh"
new_origin app
out=$("$HERE/install.sh" "$T/work/app" --tz Europe/Berlin 2>&1)
rc=$?
br=sessions-kit-install
check "install: exit 0" '((rc == 0))' "$out"
check "install: reports added kit files and the appended section" \
  'grep -q "added      .claude/settings.json" <<<"$out" && grep -q "added      scripts/session/start.sh" <<<"$out" && grep -q "CLAUDE.md  Working method section appended" <<<"$out"' "$out"
check "install: main checkout stays on main and clean" \
  '[ "$(git -C "$T/work/app" symbolic-ref --short HEAD)" = main ] && [ -z "$(git -C "$T/work/app" status --porcelain)" ] && ! git -C "$T/work/app" show-ref --quiet --verify refs/heads/$br'
check "install: branch pushed to origin" 'git -C "$T/app.git" rev-parse --quiet --verify refs/heads/$br >/dev/null'
tree=$(git -C "$T/app.git" ls-tree -r --name-only $br)
check "install: commit holds the kit and CLAUDE.md" \
  'for f in .claude/settings.json .claude/hooks/wait-for-reply.sh .claude/hooks/no-terminal-questions.sh .claude/hooks/reviewer-bash-guard.sh .claude/agents/fable-reviewer.md scripts/session/start.sh scripts/session/stats.sh scripts/session/config.sh docs/sessions.md handoffs/_TEMPLATE.md CLAUDE.md; do grep -qx "$f" <<<"$tree" || exit 1; done' "$tree"
check "install: scripts are executable in the commit" \
  '[ "$(git -C "$T/app.git" ls-tree $br scripts/session/start.sh | cut -c1-6)" = 100755 ] && [ "$(git -C "$T/app.git" ls-tree $br .claude/hooks/wait-for-reply.sh | cut -c1-6)" = 100755 ]'
check "install: placeholders filled in (no {{...}} left)" '! git -C "$T/app.git" grep -q "{{[A-Z]*}}" $br'
check "install: deny rules name main; config has main, origin, the time zone" \
  'git -C "$T/app.git" show $br:.claude/settings.json | grep -qF "\"Bash(git push * main*)\"" && git -C "$T/app.git" show $br:scripts/session/config.sh | grep -qx "SESSIONS_TZ=Europe/Berlin"'
check "install: settings raise the stop-hook block cap" \
  '[ "$(git -C "$T/app.git" show $br:.claude/settings.json | jq -r .env.CLAUDE_CODE_STOP_HOOK_BLOCK_CAP)" = 20 ]'
check "install: CLAUDE.md keeps the project rules and gains the section once" \
  'c=$(git -C "$T/app.git" show $br:CLAUDE.md); grep -q "Be nice" <<<"$c" && [ "$(grep -c "sessions-kit:begin" <<<"$c")" = 1 ] && grep -q "../app-<name>" <<<"$c"'
check "install: plan branch is an orphan with only README.md" \
  '[ "$(git -C "$T/app.git" ls-tree --name-only plan)" = README.md ] && [ -z "$(git -C "$T/app.git" log --format=%P -1 plan)" ]'
check "install: PR opened with gh into main" 'grep -q "gh pr create --base main --head $br" "$STUB_LOG"' "$(cat "$STUB_LOG")"

: >"$STUB_LOG"
before=$(git -C "$T/app.git" rev-parse $br plan)
out=$("$HERE/install.sh" "$T/work/app" --tz Europe/Berlin 2>&1)
rc=$?
check "install again (PR pending): nothing to change, no commit, no PR" \
  '((rc == 0)) && grep -q "Nothing to change" <<<"$out" && [ "$(git -C "$T/app.git" rev-parse $br plan)" = "$before" ] && ! grep -q "pr create" "$STUB_LOG"' "$out"

# Merge the PR (squash-like: main gets the branch's tree), delete the branch.
(
  cd "$T/seed-app" && git fetch -q "$T/app.git" main $br && git checkout -q -B main FETCH_HEAD &&
    git fetch -q "$T/app.git" $br && git checkout -q FETCH_HEAD -- . && git commit -qm "Install sessions-kit (#1)" &&
    git push -q "$T/app.git" HEAD:main && git push -q "$T/app.git" --delete $br
)
git -C "$T/work/app" pull -q --prune
out=$("$HERE/install.sh" "$T/work/app" --tz Europe/Berlin 2>&1)
rc=$?
check "install after merge: nothing to change, no new branch" \
  '((rc == 0)) && grep -q "Nothing to change" <<<"$out" && ! git -C "$T/app.git" rev-parse --quiet --verify refs/heads/$br >/dev/null' "$out"

new_origin app2
(
  cd "$T/seed-app2" && mkdir -p .claude docs && echo '{"model": "sonnet"}' >.claude/settings.json &&
    printf '# Sessions\nours\n' >docs/sessions.md && git add . && git commit -qm "own settings" && git push -q "$T/app2.git" HEAD:main
)
git -C "$T/work/app2" pull -q
out=$("$HERE/install.sh" "$T/work/app2" --no-pr 2>&1)
rc=$?
check "differing files: kept, with a diff shown, others added" \
  '((rc == 0)) && grep -q "kept       .claude/settings.json" <<<"$out" && grep -q "kept       docs/sessions.md" <<<"$out" && grep -q "^      -{\"model\": \"sonnet\"}" <<<"$out" && grep -q "added      scripts/session/start.sh" <<<"$out"' "$out"
check "differing files: the repo's versions are what got committed" \
  '[ "$(git -C "$T/app2.git" show sessions-kit-install:.claude/settings.json)" = "{\"model\": \"sonnet\"}" ]'
check "--no-pr: pushed, no PR, prints the command" '! grep -q "pr create" "$STUB_LOG" && grep -q "Open the PR with: gh pr create" <<<"$out"' "$out"
out=$("$HERE/install.sh" "$T/work/app2" --no-pr --force 2>&1)
rc=$?
check "--force: replaces the differing files on the pending branch" \
  '((rc == 0)) && grep -q "replaced   .claude/settings.json" <<<"$out" && git -C "$T/app2.git" show sessions-kit-install:.claude/settings.json | grep -q wait-for-reply' "$out"
out=$("$HERE/install.sh" "$T/work/app2" --no-pr --force 2>&1)
check "--force again: nothing to change" 'grep -q "Nothing to change" <<<"$out"' "$out"

new_origin app3
out=$("$HERE/install.sh" "$T/work/app3" --dry-run 2>&1)
rc=$?
check "--dry-run: lists the changes, pushes nothing, leaves no worktree" \
  '((rc == 0)) && grep -q "added      .claude/settings.json" <<<"$out" && grep -q "would create the orphan branch" <<<"$out" && [ "$(git -C "$T/app3.git" for-each-ref --format="%(refname)")" = refs/heads/main ] && [ "$(git -C "$T/work/app3" worktree list | wc -l)" = 1 ]' "$out"

mkdir -p "$T/work/norepo"
out=$("$HERE/install.sh" "$T/work/norepo" 2>&1)
rc=$?
check "not a repo: clear error" '((rc != 0)) && grep -q "not inside a git repository" <<<"$out"' "$out"

echo "== start.sh"
git clone -q "$T/app.git" "$T/chat" # the planning chat's clone
(
  cd "$T/chat" && git checkout -q plan && mkdir -p "prompts/$D" &&
    printf 'Session: demo\nLane: Feature\nSize: S\nEstimate: 0.5\nAllowed scope: src/\n\nDo the thing.\n' >"prompts/$D/1.md" &&
    printf 'Session: demo-node\nLane: Shared\n\nNode things.\n' >"prompts/$D/2.md" &&
    git add . && git commit -qm prompts && git push -q origin plan
)
cd "$T/work/app" || exit 1
: >"$STUB_LOG"
out=$(scripts/session/start.sh 1 --date $D --dry-run 2>&1)
rc=$?
check "start.sh --dry-run: new worktree ../app-demo on s/demo from origin/main" \
  '((rc == 0)) && grep -qF "session demo | branch s/demo | worktree $T/work/app-demo (new from origin/main)" <<<"$out" && [ "$(git -C "$T/work/app-demo" symbolic-ref --short HEAD)" = s/demo ]' "$out"
check "start.sh --dry-run: prints the claude command; no npm/next/.env without package.json/.env" \
  'grep -q "would run: claude --name demo --remote-control demo" <<<"$out" && ! grep -q "npm install\|next typegen" <<<"$out" && [ ! -e "$T/work/app-demo/.env" ] && [ ! -s "$STUB_LOG" ]' "$out"
(cd "$T/seed-app" && git pull -q "$T/app.git" main && printf '{"dependencies":{"next":"0.0.0"}}\n' >package.json && git add . && git commit -qm pkg && git push -q "$T/app.git" HEAD:main)
git pull -q
echo "SECRET=never-read" >.env
out=$(scripts/session/start.sh 2 --date $D --dry-run 2>&1)
check "start.sh --dry-run with package.json (next) and .env: npm install, next typegen, .env linked" \
  'grep -q "would run: npm install" <<<"$out" && grep -q "would run: npx next typegen" <<<"$out" && [ "$(readlink "$T/work/app-demo-node/.env")" = ../app/.env ]' "$out"
rm -f .env
out=$(scripts/session/start.sh 1 --date $D 2>&1)
check "start.sh (real run, stub claude): reuses the worktree and starts claude with the prompt and the cap" \
  'grep -q "(reused)" <<<"$out" && grep -q "^claude --name demo --remote-control demo Session: demo" "$STUB_LOG"' "$out$(cat "$STUB_LOG")"
out=$(cd "$T/work/app-demo" && "$T/work/app/scripts/session/start.sh" 1 --date $D --dry-run 2>&1)
check "start.sh from a session worktree: refused" 'grep -q "not from a session worktree" <<<"$out"' "$out"
cat >"$T/bin/claude-env" <<'EOF'
#!/bin/sh
echo "cap=$CLAUDE_CODE_STOP_HOOK_BLOCK_CAP" >>"$STUB_LOG"
EOF
chmod +x "$T/bin/claude-env" && ln -sf "$T/bin/claude-env" "$T/path/claude"
: >"$STUB_LOG"
scripts/session/start.sh 1 --date $D >/dev/null 2>&1
check "start.sh exports CLAUDE_CODE_STOP_HOOK_BLOCK_CAP=20 for claude" 'grep -qx "cap=20" "$STUB_LOG"' "$(cat "$STUB_LOG")"
ln -sf "$T/bin/claude" "$T/path/claude"

echo "== s command"
mkdir -p "$T/home"
printf "alias s='echo old'\n" >"$T/home/.bashrc"
out=$(HOME=$T/home XDG_DATA_HOME= "$HERE/install-s-command.sh" 2>&1)
check "install-s-command: copies s.sh, prints the rc line, warns about the old alias, edits no rc" \
  '[ -f "$T/home/.local/share/sessions-kit/s.sh" ] && grep -qF ". \"$T/home/.local/share/sessions-kit/s.sh\"" <<<"$out" && grep -q "existing s in" <<<"$out" && [ "$(cat "$T/home/.bashrc")" = "alias s='"'"'echo old'"'"'" ]' "$out"
out=$(HOME=$T/home XDG_DATA_HOME= "$HERE/install-s-command.sh" 2>&1)
check "install-s-command again: unchanged" 'grep -q "^unchanged:" <<<"$out"' "$out"
# shellcheck source=/dev/null
. "$T/home/.local/share/sessions-kit/s.sh"
mkdir -p "$T/work/app-demo/deep/dir"
out=$(cd "$T/work/app-demo/deep/dir" && s 1 --date $D --dry-run 2>&1)
check "s from inside a session worktree runs the main checkout's start.sh" \
  'grep -qF "worktree $T/work/app-demo (reused)" <<<"$out"' "$out"
out=$(cd "$T" && s 1 --date $D --dry-run 2>&1)
check "s outside a repo without S_DEFAULT_REPO: clear error" 'grep -q "no sessions-kit here" <<<"$out"' "$out"
out=$(cd "$T" && S_DEFAULT_REPO="$T/work/app" s 1 --date $D --dry-run 2>&1)
check "s outside a repo with S_DEFAULT_REPO" 'grep -q "(reused)" <<<"$out"' "$out"

echo "== hooks"
H="$T/work/app/.claude/hooks"
wt="$T/work/app-demo"
hook() { # stdin-json, env assignments via env
  (cd "$wt" && CLAUDE_PROJECT_DIR="$wt" SESSION_REPLY_MAX_WAIT=1 SESSION_REPLY_POLL_INTERVAL=1 "$H/wait-for-reply.sh" <<<"$1" 2>&1)
}
out=$(cd "$T/work/app" && CLAUDE_PROJECT_DIR="$T/work/app" "$H/wait-for-reply.sh" <<<'{}' 2>&1)
check "stop hook on main (not s/*): no-op" '[ -z "$out" ]' "$out"
out=$(hook '{}')
check "stop hook without a handoff: no-op" '[ -z "$out" ]' "$out"
mkdir -p "$wt/handoffs" && printf '# Session: demo\n- Status: in progress\n' >"$wt/handoffs/demo.md"
out=$(hook '{}')
check "stop hook with Status: in progress: no-op" '[ -z "$out" ]' "$out"
printf '# Session: demo\n- Status: waiting\n\n## Waiting for\n1. Plan ok?\n' >"$wt/handoffs/demo.md"
out=$(hook '{}')
check "waiting but not pushed: asks once to push" 'jq -e ".decision == \"block\" and (.reason | test(\"not on origin/s/demo\"))" <<<"$out" >/dev/null' "$out"
out=$(hook '{"stop_hook_active": true}')
check "waiting but not pushed, second stop: allowed with a message" 'jq -e ".systemMessage | test(\"not pushed\")" <<<"$out" >/dev/null' "$out"
git -C "$wt" add handoffs && git -C "$wt" commit -qm "docs: wait" && git -C "$wt" push -q origin s/demo
(cd "$T/chat" && git pull -q origin plan && mkdir -p replies/demo && printf 'Plan approved. Go.\n' >replies/demo/001.md && git add . && git commit -qm r1 && git push -q origin plan)
out=$(hook '{}')
check "reply 001 delivered as a block with the text" \
  'jq -e ".decision == \"block\" and (.reason | test(\"Reply 001\")) and (.reason | test(\"Plan approved. Go.\")) and (.reason | test(\"project owner\"))" <<<"$out" >/dev/null' "$out"
out=$(hook '{"stop_hook_active": true}')
check "same handoff after a delivered reply: not waiting again" 'jq -e ".systemMessage | test(\"Handoff unchanged\")" <<<"$out" >/dev/null' "$out"
printf '# Session: demo\n- Status: waiting\n\n## Waiting for\n1. PR ready?\n' >"$wt/handoffs/demo.md"
git -C "$wt" commit -qam "docs: wait 2" && git -C "$wt" push -q origin s/demo
out=$(hook '{"stop_hook_active": true}')
check "no new reply: re-arms; with the cap unset (Claude Code default 8) it plans 9 waits (wait 1 of 9)" \
  'jq -e ".decision == \"block\" and (.reason | test(\"wait 1 of 9\"))" <<<"$out" >/dev/null' "$out"
for i in 2 3; do out=$(CLAUDE_CODE_STOP_HOOK_BLOCK_CAP=3 hook '{"stop_hook_active": true}'); done
check "block cap 3: third re-arm still blocks (wait 3 of 4)" 'jq -e ".reason | test(\"wait 3 of 4\")" <<<"$out" >/dev/null' "$out"
out=$(CLAUDE_CODE_STOP_HOOK_BLOCK_CAP=3 hook '{"stop_hook_active": true}')
check "block cap 3: next one stops with a plain STOPPED LISTENING message naming the cap and the resume command" \
  'jq -e "(.decision == null) and (.systemMessage | test(\"STOPPED LISTENING\")) and (.systemMessage | test(\"CLAUDE_CODE_STOP_HOOK_BLOCK_CAP=3\")) and (.systemMessage | test(\"type .continue.\")) and (.systemMessage | test(\"s 1 --date $D --resume\"))" <<<"$out" >/dev/null' "$out"
out=$(CLAUDE_CODE_STOP_HOOK_BLOCK_CAP=20 SESSION_REPLY_MAX_ROUNDS=2 hook '{}')
out=$(CLAUDE_CODE_STOP_HOOK_BLOCK_CAP=20 SESSION_REPLY_MAX_ROUNDS=2 hook '{"stop_hook_active": true}')
check "cap 20, 2 rounds: a new turn starts at 1; round 2 blocks (wait 2 of 3)" 'jq -e ".reason | test(\"wait 2 of 3\")" <<<"$out" >/dev/null' "$out"
out=$(CLAUDE_CODE_STOP_HOOK_BLOCK_CAP=20 SESSION_REPLY_MAX_ROUNDS=2 hook '{"stop_hook_active": true}')
check "cap 20, 2 rounds: then STOPPED LISTENING naming the hook's own limit" \
  'jq -e "(.systemMessage | test(\"STOPPED LISTENING\")) and (.systemMessage | test(\"limit of 3 waits\"))" <<<"$out" >/dev/null' "$out"
out=$(CLAUDE_CODE_STOP_HOOK_BLOCK_CAP=0 SESSION_REPLY_MAX_ROUNDS=2 hook '{}')
check "cap 0 (no cap): the hook's own limit applies (wait 1 of 3)" 'jq -e ".reason | test(\"wait 1 of 3\")" <<<"$out" >/dev/null' "$out"
(cd "$T/chat" && printf 'Approved, merge.\n' >replies/demo/002.md && printf 'And tag it.\n' >replies/demo/003.md && git add . && git commit -qm r23 && git push -q origin plan)
out=$(hook '{"stop_hook_active": true}')
check "replies 002 and 003 delivered together, in order" \
  'jq -e "(.reason | test(\"reply 002 003 received\")) and ((.reason | index(\"Approved, merge.\")) < (.reason | index(\"And tag it.\")))" <<<"$out" >/dev/null' "$out"

q=$(cd "$wt" && CLAUDE_PROJECT_DIR="$wt" "$H/no-terminal-questions.sh" <<<'{"tool_name":"AskUserQuestion"}')
check "no-terminal-questions: denies AskUserQuestion and points to the handoff" \
  'jq -e ".hookSpecificOutput.permissionDecision == \"deny\" and (.hookSpecificOutput.permissionDecisionReason | test(\"handoffs/demo.md\"))" <<<"$q" >/dev/null' "$q"
guard() { jq -cn --arg c "$1" '{tool_input: {command: $c}}' | "$H/reviewer-bash-guard.sh" >/dev/null 2>&1; }
check "reviewer guard: allows git diff / log / show" 'guard "git diff origin/main...HEAD" && guard "git log origin/main..HEAD" && guard "git show HEAD:README.md"'
check "reviewer guard: blocks pipes, other commands, --output, --no-index, newlines" \
  '! guard "git diff | cat" && ! guard "rm -rf /" && ! guard "git diff --output=x" && ! guard "git diff --no-index a b" && ! guard "git log
rm x" && ! guard "git push origin main"'

echo "== stats.sh"
cat >"$T/prs.json" <<'EOF'
[
 {"number":1,"headRefName":"s/alpha","createdAt":"2026-11-01T10:30:00Z","mergedAt":"2026-11-01T11:00:00Z","additions":80,"deletions":20,"changedFiles":3,
  "commits":[{"authoredDate":"2026-11-01T10:00:00Z"},{"authoredDate":"2026-11-01T10:20:00Z"}]},
 {"number":2,"headRefName":"s/beta","createdAt":"2026-11-02T10:00:00Z","mergedAt":"2026-11-02T10:12:00Z","additions":500,"deletions":300,"changedFiles":9,
  "commits":[{"authoredDate":"2026-11-02T09:00:00Z"}]},
 {"number":3,"headRefName":"s/gamma","createdAt":"2026-11-04T09:00:00Z","mergedAt":"2026-11-04T09:30:00Z","additions":40,"deletions":10,"changedFiles":1,
  "commits":[{"authoredDate":"2026-11-03T20:00:00Z"}]},
 {"number":4,"headRefName":"s/delta","createdAt":"2026-11-05T12:12:00Z","mergedAt":"2026-11-05T12:30:00Z","additions":5,"deletions":5,"changedFiles":1,
  "commits":[{"authoredDate":"2026-11-05T11:54:00Z"},{"authoredDate":"2026-11-05T12:00:00Z"}]},
 {"number":7,"headRefName":"s/other-base","baseRefName":"dev","createdAt":"2026-11-05T12:06:00Z","mergedAt":"2026-11-05T12:30:00Z","additions":1,"deletions":1,"changedFiles":1,
  "commits":[{"authoredDate":"2026-11-05T12:00:00Z"}]},
 {"number":5,"headRefName":"feature/x","createdAt":"2026-11-05T12:06:00Z","mergedAt":"2026-11-05T12:30:00Z","additions":1,"deletions":1,"changedFiles":1,
  "commits":[{"authoredDate":"2026-11-05T12:00:00Z"}]}
]
EOF
(
  cd "$T/chat" && mkdir -p prompts/2026-11-01 prompts/2026-11-02 &&
    printf 'Session: alpha\nLane: Feature (one module)\nEstimate: 1h\n\nbody\nSize: L\n' >prompts/2026-11-01/1.md &&
    printf 'Session: beta\nLane: Shared\nSize: L\nEstimate: 2\n' >prompts/2026-11-02/1.md &&
    printf 'Session: delta\nLane: Feature\n' >prompts/2026-11-02/2.md &&
    git add . && git commit -qm "stats prompts" && git push -q origin plan
)
export STUB_GH_PRS="$T/prs.json"
cd "$T/work/app" && git pull -q
out=$(scripts/session/stats.sh 2>&1)
rc=$?
tsv=$(git -C "$T/app.git" show plan:stats/sessions.tsv 2>/dev/null)
check "stats: exit 0 and writes stats/sessions.tsv on plan with the 4 s/* PRs" \
  '((rc == 0)) && [ "$(wc -l <<<"$tsv")" = 5 ] && ! grep -q "feature/x\|other-base" <<<"$tsv"' "$out
$tsv"
row() { awk -F'\t' -v n="$1" '$1 == n' <<<"$tsv"; }
check "stats: alpha = Feature, S by lines, estimate 1, work 0.50 h, review 0.50 h (a Size: in the body is ignored)" \
  '[ "$(row alpha | cut -f7-13)" = "$(printf "100\tFeature\tS\tlines\t1\t0.50\t0.50")" ]' "$(row alpha)"
check "stats: beta = declared Size L wins over 800 lines" '[ "$(row beta | cut -f8-10)" = "$(printf "Shared\tL\tprompt")" ]' "$(row beta)"
check "stats: delta claim is the first commit (0.30 h); gamma has no prompt (lane -)" \
  '[ "$(row delta | cut -f12)" = 0.30 ] && [ "$(row gamma | cut -f8)" = - ]' "$tsv"
check "stats: summary per lane x size; the 13 h overnight span is excluded" \
  'grep -qE "^-  +S +1 +- +- +- +0\.5 +1$" <<<"$out" && grep -qE "^Feature +S +2 +0\.4 " <<<"$out" && grep -qE "^Shared +L +1 +1\.0 " <<<"$out"' "$out"
check "stats: an overall row (all x all) with the median review_h" 'grep -qE "^all +all +4 +0\.5 " <<<"$out"' "$out"
check "stats: estimate vs actual and the planner bias" \
  'grep -qE "^alpha +1\.0 +0\.5 +0\.50x" <<<"$out" && grep -q "Planner bias: actual is 0.50x the estimate (median over 2 sessions" <<<"$out"' "$out"
before=$(git -C "$T/app.git" rev-parse plan)
out=$(scripts/session/stats.sh 2>&1)
check "stats again: up to date, no new plan commit" \
  'grep -q "is up to date" <<<"$out" && [ "$(git -C "$T/app.git" rev-parse plan)" = "$before" ]' "$out"
jq '[.[] | select(.number != 1)] + [{"number":6,"headRefName":"s/eps","createdAt":"2026-11-06T10:00:00Z","mergedAt":"2026-11-06T10:30:00Z","additions":1000,"deletions":900,"changedFiles":20,"commits":[{"authoredDate":"2026-11-06T09:00:00Z"}]}]' "$T/prs.json" >"$T/prs2.json"
out=$(STUB_GH_PRS="$T/prs2.json" scripts/session/stats.sh --no-write 2>&1)
check "stats --no-write: prints, changes nothing" '[ "$(git -C "$T/app.git" rev-parse plan)" = "$before" ] && grep -qE "^- +L +1 " <<<"$out"' "$out"
out=$(STUB_GH_PRS="$T/prs2.json" scripts/session/stats.sh 2>&1)
tsv=$(git -C "$T/app.git" show plan:stats/sessions.tsv)
check "stats refresh: new PR appended, rows of PRs gh no longer lists are kept" \
  '[ "$(wc -l <<<"$tsv")" = 6 ] && [ -n "$(row alpha)" ] && [ "$(row eps | cut -f9)" = L ]' "$tsv"
check "stats: plan keeps its other files" '[ -n "$(git -C "$T/app.git" ls-tree --name-only plan replies/demo/001.md)" ]'

echo "== start.sh tmux handling (tests/start.test.sh)"
PATH="$T/path:/usr/bin:/bin" bash "$HERE/tests/start.test.sh" >"$T/start.out" 2>&1
if [ $? -eq 0 ]; then ok "tests/start.test.sh ($(grep -c '^ok' "$T/start.out") cases)"; else
  bad "tests/start.test.sh"
  grep -A8 '^FAIL' "$T/start.out" | sed 's/^/     | /'
fi

echo "== dogfood copy at the toolkit root"
root=$(cd "$HERE/.." && pwd)
if [ -f "$root/.claude/hooks/wait-for-reply.sh" ] && [ -f "$root/sessions-kit/install.sh" ]; then
  # Copy the installed files into a throwaway repo of the same name and re-install there.
  d="$T/dog/$(basename "$(git -C "$root" rev-parse --path-format=absolute --git-common-dir | sed 's|/\.git$||')")"
  mkdir -p "$d" && git init -q --bare "$T/dog.git"
  (cd "$root" && git ls-files -z .claude scripts/session docs/sessions.md handoffs/_TEMPLATE.md CLAUDE.md | xargs -0 cp --parents -t "$d")
  (
    cd "$d" && git init -q && git add . && git commit -qm dog && git push -q "$T/dog.git" HEAD:main &&
      git remote add origin "$T/dog.git" && git fetch -q origin && git checkout -q -b check &&
      git push -q origin "$(git commit-tree "$(git mktree </dev/null)" -m plan):refs/heads/plan"
  )
  tz=$(sed -n 's/^SESSIONS_TZ=//p' "$root/scripts/session/config.sh")
  out=$("$HERE/install.sh" "$d" --here --tz "$tz" 2>&1)
  check "toolkit root's installed copy matches the kit (re-install: all unchanged, nothing kept)" \
    'grep -q "Nothing to change" <<<"$out" && grep -qE "^Files: 0 added, 0 replaced, [0-9]+ unchanged, 0 kept\.$" <<<"$out" && grep -q "CLAUDE.md  unchanged" <<<"$out"' "$out"
else
  echo "skip (no installed copy next to sessions-kit/)"
fi

if ((fail)); then echo "test.sh: FAILED"; else echo "test.sh: all passed"; fi
exit $fail
