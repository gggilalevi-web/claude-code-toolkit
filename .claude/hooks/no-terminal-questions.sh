#!/usr/bin/env bash
# PreToolUse hook (sessions-kit) for AskUserQuestion and ExitPlanMode. Nobody reads the
# terminal, so questions and plans go through the handoff file instead.
set -uo pipefail
cd "${CLAUDE_PROJECT_DIR:-.}" 2>/dev/null || true # never fail open

input=$(cat)
tool=$(jq -r '.tool_name // empty' <<<"$input" 2>/dev/null)

branch=$(git symbolic-ref --quiet --short HEAD 2>/dev/null)
name=${branch#s/}
[[ $branch == s/* && $name =~ ^[a-z0-9-]+$ ]] || name="<name>"

reason="${tool:-This tool} is disabled in these sessions: nobody reads the terminal. Write your plan or questions into handoffs/$name.md under \"## Waiting for\" (numbered; each question with your recommendation), set \"Status: waiting\", commit, push to s/$name and end your turn. The Stop hook delivers the reply from the plan branch. If plan mode keeps you from editing, end the turn with one line saying plan mode must be switched off."

if command -v jq >/dev/null; then
  jq -cn --arg r "$reason" \
    '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: $r}}'
  exit 0
fi
echo "$reason" >&2
exit 2
