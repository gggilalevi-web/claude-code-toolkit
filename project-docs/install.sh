#!/usr/bin/env bash
# Copy the project document templates into <repo>/docs/.
#
#   ./install.sh <repo> [--dry-run]
#
# Copies each file in templates/ to <repo>/docs/<file>. A file that already exists there is
# kept as it is, never overwritten, so this is safe to run again: it adds only what's
# missing. It prints one line per file (added / kept) and commits nothing; review and
# commit the new files yourself, on a branch.
set -euo pipefail

here_dir="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
usage="usage: install.sh <repo> [--dry-run]"
die() {
  echo "install.sh: $*" >&2
  exit 2
}

repo="" dry=0
while (($#)); do
  case $1 in
  --dry-run) dry=1 && shift ;;
  -h | --help) sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//' && exit 0 ;;
  -*) die "unknown option $1. $usage" ;;
  *)
    [ -z "$repo" ] || die "$usage"
    repo=$1 && shift
    ;;
  esac
done
[ -n "$repo" ] || die "$usage"
[ -d "$repo" ] || die "$repo: no such directory"
docs="$(cd "$repo" && pwd -P)/docs"
[ ! -e "$docs" ] || [ -d "$docs" ] || die "$docs exists and is not a folder"

((dry)) || mkdir -p "$docs"
added=0 kept=0
for src in "$here_dir"/templates/*.md; do
  f=$(basename "$src")
  if [ -e "$docs/$f" ] || [ -L "$docs/$f" ]; then
    echo "kept   docs/$f (exists)"
    kept=$((kept + 1))
  else
    ((dry)) || cp "$src" "$docs/$f"
    echo "added  docs/$f$( ((dry)) && echo ' (dry run)' || true)"
    added=$((added + 1))
  fi
done
echo "$added added, $kept kept, in $docs"
