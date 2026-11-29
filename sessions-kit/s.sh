# The `s` command for sessions-kit (bash or zsh). Source it from your shell rc:
#   . ~/.local/share/sessions-kit/s.sh
#
#   s <N> [--date YYYY-MM-DD] [--resume | --detached] [--dry-run]
#
# Runs scripts/session/start.sh of the repo you are in, from that repo's main
# checkout (also when you are inside one of its session worktrees). Outside any
# repo with the kit it uses $S_DEFAULT_REPO, if set.
# `function s` (not `s()`), so an existing alias named s can't break the definition;
# remove such an alias, it would still win when you type `s`.
function s {
  local dir="" common
  if common=$(git rev-parse --git-common-dir 2>/dev/null) && common=$(cd "$common" 2>/dev/null && pwd); then
    case $common in
    */.git) dir=${common%/.git} ;;
    *) dir=$(git rev-parse --show-toplevel 2>/dev/null) ;;
    esac
  fi
  if [ -z "$dir" ] || [ ! -x "$dir/scripts/session/start.sh" ]; then
    dir=${S_DEFAULT_REPO:-}
  fi
  if [ -z "$dir" ] || [ ! -x "$dir/scripts/session/start.sh" ]; then
    echo "s: no sessions-kit here (scripts/session/start.sh). cd into a repo that has it, or set S_DEFAULT_REPO." >&2
    return 1
  fi
  (cd "$dir" && ./scripts/session/start.sh "$@")
}
