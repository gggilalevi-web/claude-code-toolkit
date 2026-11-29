#!/usr/bin/env bash
# Opt-in: install the generic `s` shell command for sessions-kit.
#
#   ./install-s-command.sh [--dir DIR]
#
# Copies s.sh to DIR (default ${XDG_DATA_HOME:-~/.local/share}/sessions-kit/) and
# prints the line to add to your shell rc. It never edits ~/.bashrc or ~/.zshrc.
# Running it again only refreshes the copy.
set -euo pipefail

here_dir="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
dir="${XDG_DATA_HOME:-$HOME/.local/share}/sessions-kit"
while (($#)); do
  case $1 in
  --dir)
    (($# >= 2)) || { echo "usage: install-s-command.sh [--dir DIR]" >&2; exit 1; }
    dir=$2 && shift 2
    ;;
  -h | --help) sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//' && exit 0 ;;
  *) echo "usage: install-s-command.sh [--dir DIR]" >&2 && exit 1 ;;
  esac
done

mkdir -p "$dir"
if cmp -s "$here_dir/s.sh" "$dir/s.sh"; then
  echo "unchanged: $dir/s.sh"
else
  cp "$here_dir/s.sh" "$dir/s.sh"
  echo "installed: $dir/s.sh"
fi

line="[ -f \"$dir/s.sh\" ] && . \"$dir/s.sh\""
rcs=()
for rc in "$HOME/.bashrc" "$HOME/.zshrc"; do [ -f "$rc" ] && rcs+=("$rc"); done
((${#rcs[@]})) || rcs=("$HOME/.bashrc")

echo
for rc in "${rcs[@]}"; do
  if grep -qF "$dir/s.sh" "$rc" 2>/dev/null; then
    echo "$rc already sources it; nothing to add."
    continue
  fi
  echo "Add this line to $rc (this script does not edit it), then open a new terminal:"
  echo
  echo "  $line"
  echo
  if grep -nE "^[[:space:]]*(alias[[:space:]]+s=|s[[:space:]]*\(\)|function[[:space:]]+s([[:space:]]|\{|$))" "$rc" 2>/dev/null | sed "s|^|  existing s in $rc line |"; then
    echo "  Remove or rename that existing s first: an alias named s wins over the function."
    echo
  fi
done
echo "Then, inside any repo with sessions-kit (or one of its worktrees): s <N>, s <N> --resume, s <N> --dry-run."
echo "Optional: export S_DEFAULT_REPO=<path-to-repo> to use s from outside a repo."
