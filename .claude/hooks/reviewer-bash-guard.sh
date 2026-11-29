#!/usr/bin/env bash
# PreToolUse hook (sessions-kit) for the fable-reviewer subagent: Bash may only run a single
# `git diff`, `git log` or `git show`, with no shell operators.
set -uo pipefail

input=$(cat)
if command -v jq >/dev/null; then
  cmd=$(jq -r '.tool_input.command // empty' <<<"$input")
else
  echo "reviewer-bash-guard: jq is required" >&2
  exit 2
fi

# --output writes a file and --no-index reads files outside the repository.
if [[ $cmd =~ ^git[[:space:]]+(diff|log|show)([[:space:]]|$) && ! $cmd =~ [\;\&\|\<\>\`\$\(\)] &&
  $cmd != *$'\n'* && $cmd != *--output* && $cmd != *--no-index* ]]; then
  exit 0
fi
echo "Read-only reviewer: Bash is limited to a single git diff, git log or git show (no pipes, redirects, substitutions, --output or --no-index)." >&2
exit 2
