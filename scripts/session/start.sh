#!/usr/bin/env bash
# Start (or resume) a Claude Code session from a prompt on the `plan` branch (sessions-kit).
#
#   scripts/session/start.sh <N> [--date YYYY-MM-DD] [--resume | --detached] [--dry-run]
#
# Run from the repo's main checkout (or use the `s` shell function, which finds it).
# Reads <remote>/plan:prompts/<date>/<N>.md, whose first line is `Session: <name>`,
# prepares the worktree ../<repo>-<name> on branch s/<name>, and starts Claude Code
# there with Remote Control on. The main checkout itself never changes branch.
# In a new worktree it also runs, only when they apply:
#   npm install        if the repo has package.json
#   npx next typegen   if package.json depends on next
#   .env symlink       if the main checkout has a .env (linked by name, never read)
# --dry-run prepares the worktree but only prints those commands and the tmux/claude ones.
#
# Settings come from scripts/session/config.sh (main branch, remote, time zone for
# the default --date); without it: main, origin, the system time zone.
#
# With tmux installed, Claude runs in a detached tmux session `s<N>` (dots in N
# become dashes: 2.1 -> s2-1), and the terminal switches to it (inside tmux) or
# attaches to it (outside). If that tmux session is still running, it only
# switches to it. The tmux session records "<name> <date>" in its @session
# option; an existing s<N> that runs another session (e.g. one left from an
# earlier day) stops the script instead. Without tmux, Claude runs in this terminal.
#
# --detached (needs tmux; not with --resume) creates s<N> the same way but neither
# attaches nor switches to it. After START_SH_DETACHED_PROBE seconds (default 3)
# it checks that Claude is still running in s<N> and prints
# `started s<N> (<name>) detached` and exits 0, or exits non-zero if the pane
# already ended. If s<N> already runs this session, it prints "already running"
# and exits 0. Meant for an external auto-start service.
#
# A new start (not --resume) refuses a branch whose handoff says "Status: done";
# a new worktree marks the replies already on plan for this name as read. --resume tells
# Claude to end its turn when the handoff is waiting, so the Stop hook delivers
# any reply that arrived meanwhile.
set -euo pipefail

self="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")"

die() {
  echo "start.sh: $*" >&2
  exit 1
}

usage="usage: scripts/session/start.sh <N> [--date YYYY-MM-DD] [--resume | --detached] [--dry-run]"
n="" date="" resume=0 dry=0 detached=0
while (($#)); do
  case $1 in
  --date)
    (($# >= 2)) || die "$usage"
    date=$2
    shift 2
    ;;
  --resume) resume=1 && shift ;;
  --dry-run) dry=1 && shift ;;
  --detached) detached=1 && shift ;;
  -h | --help) echo "$usage" && exit 0 ;;
  -*) die "unknown option $1. $usage" ;;
  *)
    [ -z "$n" ] || die "$usage"
    n=$1
    shift
    ;;
  esac
done
[ -n "$n" ] || die "$usage"
[[ $n =~ ^[A-Za-z0-9]+(\.[A-Za-z0-9]+)*$ ]] || die "invalid prompt number '$n' (like 2 or 2.1)"
if ((detached)); then
  ((!resume)) || die "--detached cannot be combined with --resume"
  [ -z "${START_SH_IN_TMUX:-}" ] || die "--detached cannot run inside a session's tmux"
  command -v tmux >/dev/null 2>&1 || die "--detached needs tmux, which is not installed (or not on PATH)"
  probe=${START_SH_DETACHED_PROBE:-3}
  [[ $probe =~ ^[0-9]+$ ]] || die "START_SH_DETACHED_PROBE must be a whole number of seconds"
fi

root=$(git rev-parse --show-toplevel 2>/dev/null) || die "run this from the repo's main checkout"
[ "$(git rev-parse --absolute-git-dir)" = "$(cd "$root" && cd "$(git rev-parse --git-common-dir)" && pwd)" ] ||
  die "run this from the main checkout, not from a session worktree"
cd "$root"

SESSIONS_MAIN_BRANCH=main SESSIONS_REMOTE=origin SESSIONS_TZ=""
# shellcheck source=/dev/null
[ -f scripts/session/config.sh ] && . scripts/session/config.sh
main=$SESSIONS_MAIN_BRANCH remote=$SESSIONS_REMOTE

if [ -z "$date" ]; then
  if [ -n "$SESSIONS_TZ" ]; then date=$(TZ=$SESSIONS_TZ date +%F); else date=$(date +%F); fi
fi
[[ $date =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || die "invalid date '$date' (YYYY-MM-DD)"

git fetch --quiet "$remote" "+refs/heads/plan:refs/remotes/$remote/plan" || die "cannot fetch the plan branch from $remote"
file="prompts/$date/$n.md"
prompt=$(git show "refs/remotes/$remote/plan:$file" 2>/dev/null) || die "no prompt at plan:$file"
prompt=${prompt//$'\r'/}
first=${prompt%%$'\n'*}
[[ $first =~ ^Session:[[:space:]]*([^[:space:]]*)[[:space:]]*$ ]] || die "first line of plan:$file must be 'Session: <name>'"
name=${BASH_REMATCH[1]}
[[ $name =~ ^[a-z0-9-]+$ ]] || die "invalid session name '$name' in plan:$file (allowed: a-z, 0-9, -)"

branch="s/$name"
wt="$(dirname "$root")/$(basename "$root")-$name"

# A handoff with "Status: done" belongs to a finished session; a new start under
# that name would build on its old, usually merged, branch.
is_done() { grep -Eiq '^[-*[:space:]]*(\*\*)?Status:?(\*\*)?:?[[:space:]]*done([^[:alnum:]]|$)'; }
refuse_done() { die "$branch belongs to a finished session (handoffs/$name.md says Status: done). Give the new session another name in the prompt."; }

run() {
  if ((dry)); then
    printf 'would run:'
    printf ' %q' "$@"
    printf '\n'
  else
    "$@"
  fi
}

registered=$(git worktree list --porcelain | sed -n 's/^worktree //p' | grep -Fx "$wt" || true)
if [ -n "$registered" ]; then
  [ "$(git -C "$wt" symbolic-ref --quiet --short HEAD || true)" = "$branch" ] ||
    die "$wt exists but is not on $branch"
  how="reused"
elif ((resume)); then
  die "--resume needs the existing worktree $wt"
elif [ -e "$wt" ]; then
  die "$wt exists but is not a git worktree of $root"
else
  if git show-ref --quiet --verify "refs/heads/$branch"; then
    old=$(git show "refs/heads/$branch:handoffs/$name.md" 2>/dev/null) && is_done <<<"$old" && refuse_done
    git worktree add --quiet "$wt" "$branch"
    how="attached to local $branch"
  elif git fetch --quiet "$remote" "+refs/heads/$branch:refs/remotes/$remote/$branch" 2>/dev/null; then
    old=$(git show "refs/remotes/$remote/$branch:handoffs/$name.md" 2>/dev/null) && is_done <<<"$old" && refuse_done
    git worktree add --quiet --track -b "$branch" "$wt" "$remote/$branch"
    how="attached to $remote/$branch"
  else
    git fetch --quiet "$remote" "$main"
    git worktree add --quiet --no-track -b "$branch" "$wt" "$remote/$main"
    how="new from $remote/$main"
  fi
  # Optional, stack-specific steps: each runs only when the repo has what it needs.
  # The env file is linked by name only; it is never opened here.
  if [ -e "$root/.env" ] && [ ! -e "$wt/.env" ] && [ ! -L "$wt/.env" ]; then
    ln -s "../$(basename "$root")/.env" "$wt/.env"
  fi
  if [ -f "$wt/package.json" ]; then
    (cd "$wt" && run npm install)
    # Next.js route types (PageProps, LayoutProps) for `tsc --noEmit`.
    if grep -Eq '"next"[[:space:]]*:' "$wt/package.json"; then
      (cd "$wt" && run npx next typegen)
    fi
  fi
  # Replies already on plan for this name were written to an earlier session
  # with the same name; mark them read in the new worktree so the Stop hook
  # skips them. A reused worktree keeps its marker (its replies may be pending).
  seen=$(git ls-tree --name-only "refs/remotes/$remote/plan" "replies/$name/" | sed -n 's|.*/\([0-9]\{3\}\)\.md$|\1|p' | sort | tail -n 1)
  seen=$((10#${seen:-0}))
  if ((seen)); then
    new_state="$(git -C "$wt" rev-parse --absolute-git-dir)/session-channel"
    echo "replies up to $(printf %03d "$seen") on plan are from an earlier session named $name; marking them read"
    if ((dry)); then
      echo "would write $seen to $new_state/last-reply"
    else
      mkdir -p "$new_state" && echo "$seen" >"$new_state/last-reply"
    fi
  fi
fi

# Let the Stop hook print an exact resume command.
state="$(git -C "$wt" rev-parse --absolute-git-dir)/session-channel"
mkdir -p "$state"
echo "$date $n" >"$state/prompt"

# Before a new Claude starts in a reused worktree (not on --resume).
check_new_start() {
  ((resume)) || [ ! -f "$wt/handoffs/$name.md" ] || ! is_done <"$wt/handoffs/$name.md" || refuse_done
}

echo "session $name | branch $branch | worktree $wt ($how)$( ((resume)) && echo ' | resume')"

# Hand over to tmux: a detached session that re-runs this script inside it
# (START_SH_IN_TMUX=1 skips this block there), then switch or attach to it.
if [ -z "${START_SH_IN_TMUX:-}" ] && command -v tmux >/dev/null 2>&1; then
  tsess="s${n//./-}"
  attach() {
    if [ -n "${TMUX:-}" ]; then
      run tmux switch-client -t "=$tsess"
    elif ((dry)); then
      run tmux attach-session -t "=$tsess"
    else
      exec tmux attach-session -t "=$tsess"
    fi
  }
  want="$name $date"
  if tmux has-session -t "=$tsess" 2>/dev/null; then
    if [ "$(tmux display-message -p -t "=$tsess:" '#{pane_dead}')" != 1 ]; then
      have=$(tmux show-options -qv -t "=$tsess:" @session)
      [ "$have" = "$want" ] ||
        die "tmux session $tsess runs ${have:-a session without a recorded name}, not $want. Close it with: tmux kill-session -t $tsess, then start again."
      if ((detached)); then
        echo "already running: $tsess ($name)"
        exit 0
      fi
      echo "tmux session $tsess is already running; switching to it"
      attach
      exit 0
    fi
    run tmux kill-session -t "=$tsess" # its Claude has exited
  fi
  check_new_start
  inner=$(printf '%q ' env START_SH_IN_TMUX=1 "$self" "$n" --date "$date")
  ((resume)) && inner+="--resume"
  # @session lets a later run tell whether s<N> is still this session;
  # remain-on-exit keeps the last output on screen after Claude exits;
  # detach-on-destroy previous returns to the previous tmux session when this one is closed.
  # Session options take a pane target, so "=s<N>:" with the colon (tmux rejects "=s<N>").
  run tmux new-session -d -s "$tsess" -c "$root" "$inner" \; \
    set-option -t "=$tsess:" @session "$want" \; \
    set-option -w -t "=$tsess:" remain-on-exit on \; \
    set-option -t "=$tsess:" detach-on-destroy previous
  if ((detached)); then
    if ((!dry)); then
      # The pane can end right away (claude not on the tmux server's PATH, a refusal in
      # the inner run); remain-on-exit keeps it, marked dead.
      sleep "$probe"
      tmux has-session -t "=$tsess" 2>/dev/null && [ "$(tmux display-message -p -t "=$tsess:" '#{pane_dead}')" != 1 ] ||
        die "tmux session $tsess ended right after it started; see its last output with: tmux attach -t $tsess"
      echo "started $tsess ($name) detached"
      exit 0
    fi
    echo "would start $tsess ($name) detached"
  else
    attach
    ((dry)) || exit 0
  fi
  echo "inside tmux session $tsess:"
fi

cd "$wt"
check_new_start
# Claude Code ends a turn after this many consecutive Stop-hook blocks (default 8),
# which would cut the reply wait short. settings.json sets it too; this covers a
# settings.json that a repo kept from before the kit.
export CLAUDE_CODE_STOP_HOOK_BLOCK_CAP="${CLAUDE_CODE_STOP_HOOK_BLOCK_CAP:-20}"
if ((resume)); then
  resume_prompt="Resumed by start.sh. If handoffs/$name.md says Status: waiting, end your turn now without changes, so the Stop hook delivers any reply that arrived meanwhile. Otherwise continue where you left off."
  if ((dry)); then
    run claude --continue --remote-control "$name" "$resume_prompt"
  else
    exec claude --continue --remote-control "$name" "$resume_prompt"
  fi
else
  # Name the Remote Control session explicitly: `--remote-control [name]`
  # would otherwise take the prompt as its name.
  if ((dry)); then
    run claude --name "$name" --remote-control "$name" "<contents of plan:$file>"
  else
    exec claude --name "$name" --remote-control "$name" "$prompt"
  fi
fi
