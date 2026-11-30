#!/usr/bin/env bash
# add-project.sh - run once per project: puts a repo on the parallel-sessions method.
#
#   ./add-project.sh <path | GitHub URL | owner/repo> [--dry-run]
#
#   path        a git checkout on this server (its main checkout): used as it is.
#   URL         https://github.com/owner/repo or git@github.com:owner/repo, or
#   owner/repo  cloned into the current folder with gh (folder = the repo's name). If that
#               folder is already a clone of the same repo, it is used; if it is anything
#               else, the script stops.
#
# Then, each with its own installer (both are safe to run again):
#   - sessions-kit into the repo: prepared on a branch and opened as a PR in that repo;
#     the checkout itself never changes branch
#   - the repo onto session-autostart's repos list (already listed: says so)
# It needs setup-server.sh to have run on this server first, and stops if it hasn't.
#   --dry-run  check everything, print every step's command, run none.
# An existing path wins over owner/repo; write ./name/sub to force a path.
set -euo pipefail

HERE="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
ME=add-project.sh
KIT_BRANCH=sessions-kit-install # sessions-kit/install.sh's default branch
usage="usage: $ME <path | GitHub URL | owner/repo> [--dry-run]"
die() { # MESSAGE... : one line per argument
  echo "$ME: $1" >&2
  shift
  for l in "$@"; do echo "  $l" >&2; done
  exit 1
}

arg="" dry=0
while (($#)); do
  case $1 in
  --dry-run) dry=1 && shift ;;
  -h | --help) sed -n '2,19p' "$0" | sed 's/^# \{0,1\}//' && exit 0 ;;
  -*) echo "$ME: unknown option $1. $usage" >&2 && exit 2 ;;
  *)
    [ -z "$arg" ] || { echo "$usage" >&2 && exit 2; }
    arg=$1 && shift
    ;;
  esac
done
[ -n "$arg" ] || { echo "$usage" >&2 && exit 2; }
dry_note=""
((!dry)) || dry_note="dry run, nothing was changed"

# --- what was given ---------------------------------------------------------------------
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

kind=path
if [[ $arg =~ ^(https?|ssh):// || $arg =~ ^[^@/[:space:]]+@[^:/[:space:]]+: ]]; then
  kind=url
elif [[ $arg =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] && [ ! -e "$arg" ]; then
  kind=url # owner/repo
fi

# --- setup-server.sh first ---------------------------------------------------------------
systemctl --user cat session-autostart.service >/dev/null 2>&1 ||
  die "setup-server.sh has not been run on this server (no session-autostart service). Run it first:" \
    "$HERE/setup-server.sh" "then run this command again."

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

# --- the repo: use it, or clone it ------------------------------------------------------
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
    run clone gh repo clone "$arg" "$name"
    now+=("clone of $want at $repo${dry_note:+ (dry run: would clone)}")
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

# --- sessions-kit into the repo --------------------------------------------------------
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
open_pr() { (cd "$repo" && gh pr list --head "$KIT_BRANCH" --state open --json url --jq '.[0].url // empty' 2>/dev/null) || true; }
echo
echo "==> sessions-kit: $HERE/sessions-kit/install.sh $repo"
if ((dry)); then
  now+=("sessions-kit (dry run: would prepare its PR, unless the repo already has it)")
else
  set +e
  "$HERE/sessions-kit/install.sh" "$repo" 2>&1 | tee "$TMP/kit.log"
  rc=${PIPESTATUS[0]}
  set -e
  ((rc == 0)) || die "sessions-kit failed (exit $rc). Steps after it were not run; fix it and run the same command again."
  pr=$(grep -oE 'PR: https?://[^[:space:]]+' "$TMP/kit.log" | tail -n 1 | sed 's/^PR: //' || true)
  if [ -n "$pr" ]; then
    now+=("sessions-kit: PR $pr")
    next+=("merge the PR $pr, then update the checkout: git -C $repo pull")
  elif grep -qE '^Nothing to change|its PR is already open' "$TMP/kit.log"; then
    pr=$(open_pr)
    if [ -n "$pr" ]; then
      there+=("sessions-kit: its PR is open, $pr")
      next+=("merge the PR $pr, then update the checkout: git -C $repo pull")
    elif [ -x "$repo/scripts/session/start.sh" ]; then
      there+=("sessions-kit (on the checkout)")
    else
      there+=("sessions-kit (on the main branch, not on this checkout yet)")
      next+=("update the checkout: git -C $repo pull")
    fi
  else
    cmd=$(grep -oE 'gh pr create .*' "$TMP/kit.log" | tail -n 1 || true)
    now+=("sessions-kit: committed and pushed (see its output above)")
    next+=("open the PR${cmd:+: (cd $repo && $cmd)}, merge it, then: git -C $repo pull")
  fi
fi

# --- onto session-autostart's list -------------------------------------------------------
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

next+=("open a planning chat in claude.ai (the project with this repo and the parallel-sessions skill) and ask what to do today")

# --- summary --------------------------------------------------------------------------
group() { # TITLE ITEMS...
  echo "$1:"
  shift
  if (($#)); then printf '  - %s\n' "$@"; else echo "  (nothing)"; fi
}
echo
echo "Summary for $repo${dry_note:+ ($dry_note)}:"
group "Installed now" "${now[@]}"
group "Already there" "${there[@]}"
group "Next step" "${next[@]}"
