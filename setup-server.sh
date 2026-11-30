#!/usr/bin/env bash
# setup-server.sh - run once per server: installs what every project on it shares.
#
#   ./setup-server.sh [--dry-run]
#
# Installs, each with its own installer (all of them are safe to run again):
#   - session-autostart  systemd user service that starts released sessions
#                        (an empty repos file first; add-project.sh adds repos to it)
#   - claude-retry       systemd user service that types "try again" into stuck sessions
#   - the `s` command    copied to ~/.local/share/sessions-kit/s.sh
# A second run updates: it re-runs each installer. It never edits shell rc files: for `s`
# it checks whether ~/.bashrc / ~/.zshrc already source it and prints the line to add if not.
#
# It checks the requirements first and stops with the list of what is missing.
#   --dry-run  check the requirements, print every step's command, run none.
# Run it from a normal login shell: the services get this shell's PATH.
set -euo pipefail

HERE="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
ME=setup-server.sh
usage="usage: $ME [--dry-run]"
dry=0
while (($#)); do
  case $1 in
  --dry-run) dry=1 && shift ;;
  -h | --help) sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//' && exit 0 ;;
  *) echo "$ME: unknown argument $1. $usage" >&2 && exit 2 ;;
  esac
done

# --- requirements ---------------------------------------------------------------------
missing=()
need() { # CMD HINT
  command -v "$1" >/dev/null 2>&1 || missing+=("$1: $2")
}
need git "install git"
need gh "install the GitHub CLI: https://cli.github.com/"
need tmux "install tmux"
need python3 "install python3 (3.9 or newer)"
need curl "install curl"
need jq "install jq (the sessions-kit hooks use it)"
need claude "install Claude Code and log in: https://claude.com/claude-code"
if ! command -v systemctl >/dev/null 2>&1 || ! systemctl --user show-environment >/dev/null 2>&1; then
  missing+=("systemd user services: 'systemctl --user' does not work here (a Linux server with systemd is needed)")
fi
if command -v gh >/dev/null 2>&1 && ! gh auth status >/dev/null 2>&1; then
  missing+=("gh is not logged in: run gh auth login")
fi
if ((${#missing[@]})); then
  echo "$ME: not ready, nothing was installed. Missing:" >&2
  printf '  - %s\n' "${missing[@]}" >&2
  echo "Fix these and run $ME again." >&2
  exit 1
fi
echo "Requirements: ok (git, gh logged in, tmux, python3, curl, jq, claude, systemd user services)"

# --- steps ----------------------------------------------------------------------------
now=() there=() next=()
unit_installed() { systemctl --user cat "$1" >/dev/null 2>&1; }
run() { # LABEL CMD... : print it, run it unless --dry-run, stop on failure
  local label=$1 rc=0
  shift
  echo
  echo "==> $label: $*"
  ((dry)) && return 0
  "$@" || rc=$?
  if ((rc)); then
    echo "$ME: $label failed (exit $rc). Steps after it were not run; fix it and run $ME again." >&2
    exit "$rc"
  fi
}
step_service() { # LABEL UNIT CMD...
  local label=$1 unit=$2 had=0
  shift 2
  unit_installed "$unit" && had=1
  run "$label" "$@"
  if ((dry)); then
    if ((had)); then there+=("$label (dry run: would update)"); else now+=("$label (dry run: would install)"); fi
  elif ((had)); then
    there+=("$label (updated: its installer ran again)")
  else
    now+=("$label")
  fi
}

AUTOSTART="$HERE/session-autostart/session-autostart.sh"
run "session-autostart repos file" "$AUTOSTART" --init-repos
step_service session-autostart session-autostart.service "$HERE/session-autostart/install.sh"
step_service claude-retry claude-retry.service "$HERE/claude-retry/install.sh"

s_file="${XDG_DATA_HOME:-$HOME/.local/share}/sessions-kit/s.sh"
s_had=0
[ -f "$s_file" ] && s_had=1
run "s command" "$HERE/sessions-kit/install-s-command.sh"
if ((dry)); then
  if ((s_had)); then there+=("s command (dry run: would refresh $s_file)"); else now+=("s command (dry run: would copy to $s_file)"); fi
elif ((s_had)); then
  there+=("s command ($s_file, refreshed)")
else
  now+=("s command ($s_file)")
fi
# Which rc files source it: the same check install-s-command.sh makes; nothing is edited.
rcs=()
for rc in "$HOME/.bashrc" "$HOME/.zshrc"; do [ -f "$rc" ] && rcs+=("$rc"); done
((${#rcs[@]})) || rcs=("$HOME/.bashrc")
for rc in "${rcs[@]}"; do
  if grep -qF "$s_file" "$rc" 2>/dev/null; then
    there+=("s in $rc (it already sources s.sh)")
  else
    next+=("add this line to $rc, then open a new terminal:  [ -f \"$s_file\" ] && . \"$s_file\"")
  fi
done

next+=("add your first project: ./add-project.sh <path | GitHub URL | owner/repo>")
next+=("upload the skill: skills/install.sh ~/Downloads, then in claude.ai: Customize > Skills > + > Create skill > Upload a skill (details: skills/README.md)")

# --- summary --------------------------------------------------------------------------
group() { # TITLE ITEMS...
  echo "$1:"
  shift
  if (($#)); then printf '  - %s\n' "$@"; else echo "  (nothing)"; fi
}
echo
echo "Summary$( ((!dry)) || echo ' (dry run, nothing was changed)'):"
group "Installed now" "${now[@]}"
group "Already there" "${there[@]}"
group "Next step" "${next[@]}"
