#!/usr/bin/env bash
# Live check (not part of test.sh: it calls the real Claude Code and a model):
# does CLAUDE_CODE_STOP_HOOK_BLOCK_CAP set in a project's .claude/settings.json `env`
# reach Claude Code's stop-hook block cap?
#
#   bash tests/live-cap-check.sh [model]      (default model: haiku; a few short turns)
#
# A scratch project has a Stop hook that always blocks and counts its calls, and
# settings.json sets the cap to 2. Claude Code overrides the block after 2, so the hook
# runs 3 times. With the cap not applied it would run 9 times (default 8).
set -euo pipefail
model=${1:-haiku}
command -v claude >/dev/null || { echo "needs claude on PATH" >&2; exit 1; }
d=$(mktemp -d)
trap 'rm -rf "$d"' EXIT
mkdir -p "$d/.claude"
git -C "$d" init -q
cat >"$d/hook.sh" <<'EOF'
#!/bin/sh
cat >/dev/null
echo "cap=${CLAUDE_CODE_STOP_HOOK_BLOCK_CAP:-unset}" >>"$CLAUDE_PROJECT_DIR/calls.log"
echo '{"decision":"block","reason":"Reply with one more single word, nothing else."}'
EOF
chmod +x "$d/hook.sh"
cat >"$d/.claude/settings.json" <<'EOF'
{"env": {"CLAUDE_CODE_STOP_HOOK_BLOCK_CAP": "2"},
 "hooks": {"Stop": [{"hooks": [{"type": "command", "command": "${CLAUDE_PROJECT_DIR}/hook.sh", "timeout": 30}]}]}}
EOF
(cd "$d" && env -u CLAUDE_CODE_STOP_HOOK_BLOCK_CAP timeout 300 claude -p --model "$model" "Say hi in one word." </dev/null >/dev/null 2>&1) || true
calls=$(wc -l <"$d/calls.log" 2>/dev/null || echo 0)
echo "Stop hook ran $calls times; it saw: $(sort -u "$d/calls.log" 2>/dev/null | tr '\n' ' ')"
if [ "$calls" -eq 3 ]; then
  echo "PASS: the settings.json env value sets the cap (2 blocks, then Claude Code ended the turn)."
else
  echo "FAIL: expected 3 runs with cap 2 (9 would mean the default cap 8 applied)."
  exit 1
fi
