#!/usr/bin/env bash
# add-project.sh - the one install script: run it once per project.
#
#   ./add-project.sh <path | GitHub URL | owner/repo> [--dry-run]
#   ./add-project.sh --update-server [--dry-run]
#
# Every run checks the requirements first (systemd user services, git, gh logged in, tmux,
# python3, curl, jq, claude) and stops with the full list of what is missing, before
# anything is installed or cloned. Then it checks the project argument (nothing changes yet):
#   path        a git checkout on this server (its main checkout): used as it is.
#   URL         https://github.com/owner/repo or git@github.com:owner/repo, or
#   owner/repo  cloned into the current folder with gh (folder = the repo's name). If that
#               folder is already a clone of the same repo, it is used; if it is anything
#               else, the script stops.
# An existing path wins over owner/repo; write ./name/sub to force a path.
#
# Shared parts, once per server: whichever of these is missing is installed now, each with
# its own installer (session-autostart and claude-retry count as installed when systemd
# knows their user unit; the s command when ~/.local/share/sessions-kit/s.sh exists):
#   - session-autostart  systemd user service that starts released sessions (an empty
#                        repos file first)
#   - claude-retry       systemd user service that types "try again" into stuck sessions
#   - the `s` command    copied to ~/.local/share/sessions-kit/s.sh
# Shell rc files are never edited: if ~/.bashrc / ~/.zshrc do not source s.sh yet, the
# summary prints the line to add.
#
# The project, each step safe to run again:
#   - sessions-kit into the repo: prepared on a branch and opened as a PR in that repo;
#     the checkout itself never changes branch
#   - the repo onto session-autostart's repos list (already listed: says so)
#
#   --update-server  no project: re-run every shared installer (after a git pull of the toolkit)
#   --dry-run        check everything, print every step's command, run none.
# Run it from a normal login shell: the services get this shell's PATH.
set -euo pipefail

HERE="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
ME=add-project.sh
KIT_BRANCH=sessions-kit-install # sessions-kit/install.sh's default branch
usage="usage: $ME <path | GitHub URL | owner/repo> [--dry-run]  or  $ME --update-server [--dry-run]"
die() { # MESSAGE... : one line per argument
  echo "$ME: $1" >&2
  shift
  for l in "$@"; do echo "  $l" >&2; done
  exit 1
}

arg="" dry=0 update=0
while (($#)); do
  case $1 in
  --dry-run) dry=1 && shift ;;
  --update-server) update=1 && shift ;;
  -h | --help) sed -n '2,34p' "$0" | sed 's/^# \{0,1\}//' && exit 0 ;;
  -*) echo "$ME: unknown option $1. $usage" >&2 && exit 2 ;;
  *)
    [ -z "$arg" ] || { echo "$usage" >&2 && exit 2; }
    arg=$1 && shift
    ;;
  esac
done
if ((update)); then
  [ -z "$arg" ] || { echo "$ME: --update-server takes no project. $usage" >&2 && exit 2; }
else
  [ -n "$arg" ] || { echo "$usage" >&2 && exit 2; }
fi
dry_note=""
((!dry)) || dry_note="dry run, nothing was changed"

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
  echo "Fix these and run the same command again." >&2
  exit 1
fi
echo "Requirements: ok (git, gh logged in, tmux, python3, curl, jq, claude, systemd user services)"

now=() there=() next=()
run() { # LABEL CMD... : print it, run it unless --dry-run, stop on failure
  local label=$1 rc=0
  shift
  echo
  echo "==> $label: $*"
  ((dry)) && return 0
  "$@" || rc=$?
  ((rc == 0)) || die "$label failed (exit $rc). Steps after it were not run; fix it and run the same command again."
}

# --- the project argument: checked here, nothing changes yet ------------------------------
# A remote's identity, for comparing clones: host/owner/repo, lower case, no .git.
remote_id() { # URL | owner/repo -> prints host/owner/repo, or nothing
  local u=$1
  u=${u%/}
  u=${u%.git}
  if [[ $u =~ ^(https?|ssh)://([^@/]+@)?([^/:]+)(:[0-9]+)?/([^/]+)/([^/]+)$ ]]; then
    u="${BASH_REMATCH[3]}/${BASH_REMATCH[5]}/${BASH_REMATCH[6]}"
  elif [[ $u =~ ^[^@/]+@([^:/]+):([^/]+)/([^/]+)$ ]]; then
    u="${BASH_REMATCH[1]}/${BASH_REMATCH[2]}/${BASH_REMATCH[3]}"
  elif [[ $u =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]]; then
    u="github.com/$u"
  else
    return 0
  fi
  printf '%s' "${u,,}"
}

repo="" clone=0 want=""
if ((!update)); then
  kind=path
  if [[ $arg =~ ^(https?|ssh):// || $arg =~ ^[^@/[:space:]]+@[^:/[:space:]]+: ]]; then
    kind=url
  elif [[ $arg =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] && [ ! -e "$arg" ]; then
    kind=url # owner/repo
  fi
  if [ "$kind" = url ]; then
    want=$(remote_id "$arg")
    [ -n "$want" ] || die "cannot read owner/repo from '$arg'." "Use https://github.com/<owner>/<repo>, git@github.com:<owner>/<repo> or <owner>/<repo>."
    name=${want##*/}
    [[ $name =~ ^[A-Za-z0-9_.-]+$ && $name != . && $name != .. ]] || die "unexpected repo name '$name' in '$arg'."
    repo="$(pwd -P)/$name"
    if [ -e "$repo" ]; then
      have=""
      if [ -d "$repo" ] && [ "$(git -C "$repo" rev-parse --show-toplevel 2>/dev/null)" = "$repo" ]; then
        have=$(remote_id "$(git -C "$repo" remote get-url origin 2>/dev/null || true)")
      fi
      [ -n "$have" ] && [ "$have" = "$want" ] ||
        die "$repo already exists and is not a clone of $want${have:+ (its origin is $have)}." \
          "Nothing was changed. Run $ME from another folder, or move $repo away first."
      echo "Using the existing clone $repo"
      there+=("clone of $want at $repo")
    else
      clone=1
      # Read-only: a mistyped or inaccessible repo stops here, before the shared parts.
      gh repo view "$arg" --json name >/dev/null 2>&1 ||
        die "GitHub has no repo $want that gh can read (a typo, or no access for the gh login)." \
          "Nothing was changed. Check the name with: gh repo view $arg"
    fi
  else
    if [ ! -e "$arg" ]; then
      die "$arg does not exist. Clone the project first, then add it:" \
        "gh repo clone <owner>/<repo> \"$arg\" && $0 \"$arg\"" \
        "or let this script clone it into the current folder: $0 <owner>/<repo>"
    fi
    top=$(git -C "$arg" rev-parse --show-toplevel 2>/dev/null) ||
      die "$arg exists but is not a git repo. Clone the project into a new folder instead:" \
        "$0 <owner>/<repo>   (clones into the current folder)" \
        "or: gh repo clone <owner>/<repo> <new folder> && $0 <new folder>"
    gd=$(git -C "$top" rev-parse --absolute-git-dir)
    common=$(cd "$top" && cd "$(git rev-parse --git-common-dir)" && pwd -P)
    [ "$gd" = "$common" ] || die "$top is a worktree, not the repo's main checkout ($(dirname "$common"))." \
      "Run: $0 $(dirname "$common")"
    repo=$top
    [ "$(cd "$arg" && pwd -P)" = "$repo" ] || echo "Using the repo's top folder: $repo"
    there+=("git checkout $repo")
  fi
fi

# --- shared parts: once per server ------------------------------------------------------
unit_installed() { systemctl --user cat "$1" >/dev/null 2>&1; }
s_file="${XDG_DATA_HOME:-$HOME/.local/share}/sessions-kit/s.sh"
has_autostart=0 has_retry=0 has_s=0
unit_installed session-autostart.service && has_autostart=1
unit_installed claude-retry.service && has_retry=1
[ -f "$s_file" ] && has_s=1
shared_new=0
shared_step() { # HAD LABEL WHAT CMD... : install when missing, re-run with --update-server
  local had=$1 label=$2 what=$3
  shift 3
  if ((had && !update)); then
    there+=("$label${what:+ ($what)}")
    return 0
  fi
  run "$label" "$@"
  if ((dry)); then
    if ((had)); then there+=("$label (dry run: would update)"); else now+=("$label (dry run: would install)"); fi
  elif ((had)); then
    there+=("$label (updated: its installer ran again)")
  else
    now+=("$label${what:+ ($what)}")
  fi
  ((had)) || shared_new=1
}
if ((has_autostart && has_retry && has_s && !update)); then
  echo
  echo "Shared parts: already on this server (session-autostart, claude-retry, s command)"
  there+=("shared parts: session-autostart, claude-retry, s command")
else
  ((has_autostart && !update)) || run "session-autostart repos file" "$HERE/session-autostart/session-autostart.sh" --init-repos
  shared_step "$has_autostart" session-autostart "" "$HERE/session-autostart/install.sh"
  shared_step "$has_retry" claude-retry "" "$HERE/claude-retry/install.sh"
  shared_step "$has_s" "s command" "$s_file" "$HERE/sessions-kit/install-s-command.sh"
fi
# Which rc files source s.sh: the same check install-s-command.sh makes; nothing is edited.
rcs=()
for rc in "$HOME/.bashrc" "$HOME/.zshrc"; do [ -f "$rc" ] && rcs+=("$rc"); done
((${#rcs[@]})) || rcs=("$HOME/.bashrc")
s_next=()
for rc in "${rcs[@]}"; do
  if grep -qF "$s_file" "$rc" 2>/dev/null; then
    ((!update)) || there+=("s in $rc (it already sources s.sh)")
  else
    s_next+=("add this line to $rc, then open a new terminal:  [ -f \"$s_file\" ] && . \"$s_file\"")
  fi
done

# --- the project ------------------------------------------------------------------------
if ((!update)); then
  if ((clone)); then
    run clone gh repo clone "$arg" "${repo##*/}"
    now+=("clone of $want at $repo${dry_note:+ (dry run: would clone)}")
  fi

  # sessions-kit into the repo
  TMP=$(mktemp -d)
  trap 'rm -rf "$TMP"' EXIT
  open_pr() { (cd "$repo" && gh pr list --head "$KIT_BRANCH" --state open --json url --jq '.[0].url // empty' 2>/dev/null) || true; }
  merge_step() { # PR-URL
    next+=("merge the sessions-kit PR $1 (or tell the planning chat it is done: it merges on your approval word), then once: git -C $repo pull")
  }
  echo
  echo "==> sessions-kit: $HERE/sessions-kit/install.sh $repo"
  if ((dry)); then
    now+=("sessions-kit (dry run: would prepare its PR, unless the repo already has it)")
    [ -x "$repo/scripts/session/start.sh" ] ||
      next+=("merge the sessions-kit PR (a real run prints its link), then once: git -C $repo pull")
  else
    set +e
    "$HERE/sessions-kit/install.sh" "$repo" 2>&1 | tee "$TMP/kit.log"
    rc=${PIPESTATUS[0]}
    set -e
    ((rc == 0)) || die "sessions-kit failed (exit $rc). Steps after it were not run; fix it and run the same command again."
    pr=$(grep -oE 'PR: https?://[^[:space:]]+' "$TMP/kit.log" | tail -n 1 | sed 's/^PR: //' || true)
    if [ -n "$pr" ]; then
      now+=("sessions-kit: PR $pr")
      merge_step "$pr"
    elif grep -qE '^Nothing to change|its PR is already open' "$TMP/kit.log"; then
      pr=$(open_pr)
      if [ -n "$pr" ]; then
        there+=("sessions-kit: its PR is open, $pr")
        merge_step "$pr"
      elif [ -x "$repo/scripts/session/start.sh" ]; then
        there+=("sessions-kit (on the checkout)")
      else
        there+=("sessions-kit (on the main branch, not on this checkout yet)")
        next+=("once: git -C $repo pull")
      fi
    else
      cmd=$(grep -oE 'gh pr create .*' "$TMP/kit.log" | tail -n 1 || true)
      now+=("sessions-kit: committed and pushed (see its output above)")
      next+=("open the sessions-kit PR${cmd:+: (cd $repo && $cmd)}, merge it, then once: git -C $repo pull")
    fi
  fi

  # onto session-autostart's list
  add=("$HERE/session-autostart/session-autostart.sh" --add-repo "$repo")
  [ -x "$repo/scripts/session/start.sh" ] || add+=(--pending) # the kit's PR is not merged yet
  echo
  echo "==> session-autostart list: ${add[*]}"
  if ((dry)); then
    now+=("session-autostart list (dry run: would add $repo, unless it is listed)")
  else
    set +e
    "${add[@]}" 2>&1 | tee "$TMP/add.log"
    rc=${PIPESTATUS[0]}
    set -e
    ((rc == 0)) || die "adding $repo to session-autostart's list failed (exit $rc); see above."
    if grep -q '^already listed' "$TMP/add.log"; then
      there+=("on session-autostart's list")
    else
      now+=("on session-autostart's list")
    fi
  fi
fi

((${#s_next[@]} == 0)) || next+=("${s_next[@]}")
skill_step="upload the planning chat's skills once, from the computer you open claude.ai on: build the ZIPs with skills/install.sh (one per skill), then upload each: Customize > Skills > + > Create skill > Upload a skill (details: skills/README.md)"
if ((update)); then
  ((!shared_new)) || next+=("$skill_step" "add a project: $HERE/add-project.sh <owner>/<repo>")
else
  ((!shared_new)) || next+=("$skill_step")
  next+=("in the planning chat (claude.ai, a project with this repo and the parallel-sessions skill), say it is done, or ask what to do today")
fi

# --- summary --------------------------------------------------------------------------
group() { # TITLE ITEMS...
  echo "$1:"
  shift
  if (($#)); then printf '  - %s\n' "$@"; else echo "  (nothing)"; fi
}
echo
if ((update)); then
  echo "Summary for this server${dry_note:+ ($dry_note)}:"
else
  echo "Summary for $repo${dry_note:+ ($dry_note)}:"
fi
group "Installed now" ${now[@]+"${now[@]}"}
group "Already there" ${there[@]+"${there[@]}"}
group "Next step" ${next[@]+"${next[@]}"}
