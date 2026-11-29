#!/usr/bin/env bash
# One entry point for the toolkit: runs each tool's own installer, in order.
#
#   ./install.sh --repo <path> [--retry] [--autostart] [--s-command] [--skill] [--all] [--dry-run]
#
#   --repo PATH   install sessions-kit into the repo at PATH (its main checkout). The kit's
#                 installer prepares the change on a branch and opens a PR there; the
#                 checkout itself never changes branch.
#   --s-command   the `s` shell command (sessions-kit/install-s-command.sh). It prints the
#                 line to add to your shell rc; nothing edits rc files.
#   --skill       build the claude.ai skill ZIP (skills/install.sh); upload it by hand.
#   --retry       claude-retry as a systemd user service.
#   --autostart   session-autostart as a systemd user service, watching --repo. Needs the
#                 kit already on the repo's checkout; right after the kit's PR it is skipped
#                 with a note: merge the PR, pull, and run the same command again.
#   --all         all of the above add-ons.
#   --dry-run     print the commands it would run; run nothing.
#
# Each step prints its command and its installer's output. It stops at the first failing
# step. Every installer is safe to run again, so is this script: re-run it after an update.
# Options a tool's installer takes beyond these (e.g. sessions-kit --here or --tz): run that
# installer directly, see its README.
set -euo pipefail

HERE="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
usage="usage: install.sh --repo <path> [--retry] [--autostart] [--s-command] [--skill] [--all] [--dry-run]"
die() {
  echo "install.sh: $*" >&2
  exit 2
}

repo="" retry=0 autostart=0 scmd=0 skill=0 dry=0
while (($#)); do
  case $1 in
  --repo)
    (($# >= 2)) || die "--repo needs a path. $usage"
    repo=$2 && shift 2
    ;;
  --retry) retry=1 && shift ;;
  --autostart) autostart=1 && shift ;;
  --s-command) scmd=1 && shift ;;
  --skill) skill=1 && shift ;;
  --all) retry=1 autostart=1 scmd=1 skill=1 && shift ;;
  --dry-run) dry=1 && shift ;;
  -h | --help) sed -n '2,22p' "$0" | sed 's/^# \{0,1\}//' && exit 0 ;;
  *) die "unknown argument $1. $usage" ;;
  esac
done

[ -n "$repo" ] || ((retry || scmd || skill)) || die "nothing to install. $usage"
((!autostart)) || [ -n "$repo" ] || die "--autostart needs --repo (the repo it watches)"
if [ -n "$repo" ]; then
  [ -d "$repo" ] || die "--repo $repo: no such directory"
  repo=$(cd "$repo" && pwd -P)
  git -C "$repo" rev-parse --git-dir >/dev/null 2>&1 || die "--repo $repo: not a git checkout"
fi

steps_done=() steps_later=()
run() { # LABEL CMD... : print, run (unless dry), stop on failure
  local label=$1 rc=0
  shift
  echo
  echo "==> $label: $*"
  if ((dry)); then
    steps_done+=("$label (dry run, not run)")
    return 0
  fi
  "$@" || rc=$?
  if ((rc)); then
    echo
    echo "install.sh: $label failed (exit $rc). Steps after it were not run; fix it and run the same command again." >&2
    exit "$rc"
  fi
  steps_done+=("$label")
}

# Order: the repo first, then the commands you use with it, then the services.
[ -z "$repo" ] || run sessions-kit "$HERE/sessions-kit/install.sh" "$repo"
((!scmd)) || run s-command "$HERE/sessions-kit/install-s-command.sh"
((!skill)) || run skill "$HERE/skills/install.sh"
((!retry)) || run claude-retry "$HERE/claude-retry/install.sh"
if ((autostart)); then
  if [ -x "$repo/scripts/session/start.sh" ]; then
    run session-autostart "$HERE/session-autostart/install.sh" "$repo"
  else
    echo
    echo "==> session-autostart: skipped, $repo has no scripts/session/start.sh yet."
    steps_later+=("session-autostart: merge the sessions-kit PR, run git pull in $repo, then run this command again")
  fi
fi

echo
echo "Summary:"
for s in "${steps_done[@]}"; do echo "  done   $s"; done
for s in "${steps_later[@]}"; do echo "  later  $s"; done
