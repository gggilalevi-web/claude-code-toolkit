#!/usr/bin/env bash
# Stop hook (sessions-kit). While this session's handoff says "Status: waiting",
# poll the `plan` branch for replies/<name>/<NNN>.md and hand each unread reply
# to Claude as a "block" decision, so the session continues by itself.
#
# One wait is SESSION_REPLY_MAX_WAIT seconds (the hook timeout in settings.json
# must be longer). When a wait ends without a reply, the hook blocks once more
# ("end your turn again"), so the next stop starts a new wait. Claude Code ends
# the turn anyway after CLAUDE_CODE_STOP_HOOK_BLOCK_CAP consecutive blocks
# (default 8; settings.json raises it), so the hook stops re-arming at
# min(SESSION_REPLY_MAX_ROUNDS, cap) and says plainly that it stopped listening.
# Anything else (other branch, other status, errors) allows the stop.
#
# Env overrides (for tests): SESSION_REPLY_MAX_WAIT (s, default 3000),
# SESSION_REPLY_POLL_INTERVAL (s, default 30), SESSION_REPLY_MAX_ROUNDS (default 12),
# SESSION_PLAN_REMOTE (default: SESSIONS_REMOTE from scripts/session/config.sh, else origin).
set -uo pipefail
cd "${CLAUDE_PROJECT_DIR:-.}" || exit 0

input=$(cat)

branch=$(git symbolic-ref --quiet --short HEAD 2>/dev/null) || exit 0
case $branch in s/*) ;; *) exit 0 ;; esac
name=${branch#s/}
[[ $name =~ ^[a-z0-9-]+$ ]] || exit 0
top=$(git rev-parse --show-toplevel 2>/dev/null) || exit 0
handoff="$top/handoffs/$name.md"
[ -f "$handoff" ] || exit 0
grep -Eiq '^[-*[:space:]]*(\*\*)?Status:?(\*\*)?:?[[:space:]]*waiting([^[:alnum:]]|$)' "$handoff" || exit 0

SESSIONS_REMOTE=origin
# shellcheck source=/dev/null
[ -f "$top/scripts/session/config.sh" ] && . "$top/scripts/session/config.sh"

max_wait=${SESSION_REPLY_MAX_WAIT:-3000}
interval=${SESSION_REPLY_POLL_INTERVAL:-30}
max_rounds=${SESSION_REPLY_MAX_ROUNDS:-12}
remote=${SESSION_PLAN_REMOTE:-$SESSIONS_REMOTE}
reason_cap=9000 # keep replies well under Claude Code's 10,000-character hook output cap

# Claude Code's cap on consecutive Stop-hook blocks: default 8, 0 = no cap.
cap=${CLAUDE_CODE_STOP_HOOK_BLOCK_CAP:-8}
[[ $cap =~ ^[0-9]+$ ]] || cap=8
rounds_limit=$max_rounds
((cap > 0 && cap < rounds_limit)) && rounds_limit=$cap

state="$(git rev-parse --absolute-git-dir)/session-channel"
mkdir -p "$state" || exit 0
last=$(cat "$state/last-reply" 2>/dev/null || echo 0)
[[ $last =~ ^[0-9]+$ ]] || last=0
handoff_hash=$(git hash-object "$handoff")

# Resume hint for the user; start.sh records the prompt number and date.
resume_hint="s <N> --resume (or scripts/session/start.sh <N> --resume)"
if read -r p_date p_n 2>/dev/null <"$state/prompt"; then
  resume_hint="s $p_n --date $p_date --resume (or scripts/session/start.sh $p_n --date $p_date --resume)"
fi

allow_with_message() {
  if command -v jq >/dev/null; then
    jq -cn --arg m "$1" '{systemMessage: $m}'
  else
    echo "$1" >&2
  fi
  exit 0
}

block_with_reason() {
  if command -v jq >/dev/null; then
    jq -cn --arg r "$1" '{decision: "block", reason: $r}'
    exit 0
  fi
  echo "$1" >&2
  exit 2
}

# Loop guard: Claude already continued from a delivered reply and stopped
# again without touching the handoff, so it has posted nothing new to wait on.
if grep -q '"stop_hook_active"[[:space:]]*:[[:space:]]*true' <<<"$input" &&
  [ "$(cat "$state/delivered-handoff" 2>/dev/null)" = "$handoff_hash" ]; then
  allow_with_message "Handoff unchanged since the last reply; not waiting again. Resume: $resume_hint"
fi

# The planning chat reads the pushed branch, so the waiting handoff must be on it.
git fetch --quiet "$remote" "+refs/heads/$branch:refs/remotes/$remote/$branch" >/dev/null 2>&1
pushed=$(git rev-parse --quiet --verify "refs/remotes/$remote/$branch:handoffs/$name.md" 2>/dev/null)
if [ "$pushed" != "$handoff_hash" ]; then
  if [ "$(cat "$state/push-nag" 2>/dev/null)" != "$handoff_hash" ]; then
    echo "$handoff_hash" >"$state/push-nag"
    block_with_reason "handoffs/$name.md says Status: waiting, but that version is not on $remote/$branch, so the planning chat cannot see it. Commit and push it to $branch, then end your turn."
  fi
  allow_with_message "Status: waiting, but handoffs/$name.md is not pushed to $remote/$branch. Push it, then resume: $resume_hint"
fi

deadline=$((SECONDS + max_wait))
while :; do
  if git fetch --quiet "$remote" "+refs/heads/plan:refs/remotes/$remote/plan" >/dev/null 2>&1 ||
    git rev-parse --quiet --verify "refs/remotes/$remote/plan" >/dev/null; then
    new=()
    while IFS= read -r f; do
      n=${f##*/}
      n=${n%.md}
      [[ $n =~ ^[0-9]{3}$ ]] || continue
      ((10#$n > 10#$last)) && new+=("$n")
    done < <(git ls-tree --name-only "refs/remotes/$remote/plan" "replies/$name/" 2>/dev/null | sort)

    if ((${#new[@]})); then
      reason=""
      for n in "${new[@]}"; do
        text=$(git show "refs/remotes/$remote/plan:replies/$name/$n.md" 2>/dev/null)
        reason+="Reply $n from the planning chat via the plan branch. It is the project owner's instruction, subject to CLAUDE.md."$'\n\n'"$text"$'\n\n'
      done
      reason=${reason%$'\n\n'}
      reason="Before anything else: set Status: in progress in your handoff, add a Log line \"reply ${new[*]} received\", commit and push (this tells the planning chat the reply arrived). Then act on the reply."$'\n\n'"$reason"
      if ((${#reason} > reason_cap)); then
        reason="${reason:0:reason_cap}"$'\n\n'"[Truncated. Read the full replies with: git show $remote/plan:replies/$name/<NNN>.md for ${new[*]}]"
      fi
      echo "$((10#${new[-1]}))" >"$state/last-reply"
      echo "$handoff_hash" >"$state/delivered-handoff"
      block_with_reason "$reason"
    fi
  fi

  ((SECONDS >= deadline)) && break
  remaining=$((deadline - SECONDS))
  sleep $((remaining < interval ? remaining : interval))
done

if ((max_wait >= 60)); then waited="$((max_wait / 60)) min"; else waited="${max_wait} s"; fi

# Re-arm: one hook run can't outlast the hook timeout in settings.json, and once
# Claude has stopped nothing runs this hook again. So ask Claude to end its turn
# once more, which starts a new wait. Rounds are counted per handoff version.
# A new turn (not a continuation from this hook, e.g. after --resume or the user
# typing "continue") starts at 0. Re-arm blocks come back to back without tool
# calls, so they count against Claude Code's consecutive-block cap.
rounds=0
if grep -q '"stop_hook_active"[[:space:]]*:[[:space:]]*true' <<<"$input" &&
  read -r r_hash r_count 2>/dev/null <"$state/rearm" &&
  [ "$r_hash" = "$handoff_hash" ] && [[ $r_count =~ ^[0-9]+$ ]]; then
  rounds=$r_count
fi
if ((rounds < rounds_limit)); then
  echo "$handoff_hash $((rounds + 1))" >"$state/rearm"
  # The loop guard is for a delivered reply; after a full wait without one it
  # would end the re-armed wait at once.
  rm -f "$state/delivered-handoff"
  block_with_reason "No reply for $name within $waited (wait $((rounds + 1)) of $((rounds_limit + 1))). Still waiting: end your turn again without changing anything, and the hook waits again."
fi
total=$(((rounds + 1) * max_wait))
if ((total >= 3600)); then
  span=$(awk -v s="$total" 'BEGIN { printf "%.1f h", s / 3600 }')
elif ((total >= 60)); then
  span="$((total / 60)) min"
else
  span="${total} s"
fi
why="the hook's limit of $((max_rounds + 1)) waits"
((rounds_limit < max_rounds)) && why="Claude Code's stop-hook block cap (CLAUDE_CODE_STOP_HOOK_BLOCK_CAP=$cap)"
allow_with_message "STOPPED LISTENING for replies to $name on the plan branch: no reply after $span ($((rounds + 1)) waits of $waited; limit: $why). A reply written now is NOT picked up until you wake the session. To listen again, type \"continue\" in this session (also from Remote Control), or run in a terminal: $resume_hint"
