#!/usr/bin/env bash
# Install sessions-kit into a git repo.
#
#   ./install.sh <path-to-repo> [--here] [--branch NAME] [--no-pr] [--force] [--tz ZONE] [--dry-run]
#
# Default: prepares the change in a temporary worktree on a new branch
# (sessions-kit-install, or --branch), so the repo's own checkout never changes
# branch. It commits there, pushes the branch and opens a PR with gh.
#   --here     install into <path-to-repo> as it is checked out (it must be clean and
#              not on the main branch) and commit there; no push, no PR.
#   --no-pr    push the branch but don't open the PR (prints the command).
#   --force    overwrite files that differ from the kit (git keeps the old version;
#              an untracked file is saved as <file>.bak first). Without it they are
#              kept and their difference is shown.
#   --tz ZONE  time zone for prompt dates (default: this machine's).
#   --dry-run  show what would change; change nothing.
#
# What it changes in the repo:
#   - copies kit/ (.claude/, scripts/session/, docs/sessions.md, handoffs/_TEMPLATE.md),
#     filling in the repo name and main branch; scripts/session/config.sh is
#     written only when missing (it holds this repo's settings)
#   - appends the Working method section to CLAUDE.md between sessions-kit markers
#     (creates CLAUDE.md if missing)
#   - creates the orphan `plan` branch with a README on the remote, if there is none
# A second run with nothing new prints "nothing to change" and commits nothing.
set -euo pipefail

here_dir="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
kit="$here_dir/kit"
templates="$here_dir/templates"

die() {
  echo "install.sh: $*" >&2
  exit 1
}
usage="usage: install.sh <path-to-repo> [--here] [--branch NAME] [--no-pr] [--force] [--tz ZONE] [--dry-run]"

target="" here=0 branch="" no_pr=0 force=0 tz="" dry=0
while (($#)); do
  case $1 in
  --here) here=1 && shift ;;
  --branch)
    (($# >= 2)) || die "$usage"
    branch=$2 && shift 2
    ;;
  --no-pr) no_pr=1 && shift ;;
  --force) force=1 && shift ;;
  --tz)
    (($# >= 2)) || die "$usage"
    tz=$2 && shift 2
    ;;
  --dry-run) dry=1 && shift ;;
  -h | --help) sed -n '2,26p' "$0" | sed 's/^# \{0,1\}//' && exit 0 ;;
  -*) die "unknown option $1. $usage" ;;
  *)
    [ -z "$target" ] || die "$usage"
    target=$1 && shift
    ;;
  esac
done
[ -n "$target" ] || die "$usage"
for cmd in git sed awk diff; do command -v "$cmd" >/dev/null || die "needs $cmd"; done

top=$(git -C "$target" rev-parse --show-toplevel 2>/dev/null) || die "$target is not inside a git repository"
common=$(cd "$top" && cd "$(git rev-parse --git-common-dir)" && pwd)
# The repo's name is its main checkout's folder name, also when run from a worktree.
if [ "$(basename "$common")" = .git ]; then main_root=$(dirname "$common"); else main_root=$top; fi
repo=$(basename "$main_root")
[[ $repo =~ ^[A-Za-z0-9._-]+$ ]] || die "unexpected repo folder name '$repo'"

remote=""
git -C "$top" remote get-url origin >/dev/null 2>&1 && remote=origin
main=""
if [ -n "$remote" ]; then
  git -C "$top" fetch --quiet "$remote" 2>/dev/null || echo "install.sh: note: cannot fetch $remote; using what is known locally" >&2
  main=$(git -C "$top" symbolic-ref --quiet --short "refs/remotes/$remote/HEAD" 2>/dev/null || true)
  main=${main#"$remote"/}
  if [ -z "$main" ]; then
    for b in main master; do
      git -C "$top" show-ref --quiet --verify "refs/remotes/$remote/$b" && main=$b && break
    done
  fi
fi
if [ -z "$main" ]; then
  for b in main master; do
    git -C "$top" show-ref --quiet --verify "refs/heads/$b" && main=$b && break
  done
fi
[ -n "$main" ] || die "cannot tell the main branch (no main/master and no $remote/HEAD)"

if [ -z "$tz" ]; then
  tz=$(timedatectl show -p Timezone --value 2>/dev/null || true)
  [ -n "$tz" ] || tz=$(readlink /etc/localtime 2>/dev/null | sed -n 's|.*/zoneinfo/||p')
  [ -n "$tz" ] || tz=${TZ:-UTC}
fi
[[ $tz =~ ^[A-Za-z0-9_+./-]+$ ]] || die "invalid time zone '$tz'"

branch=${branch:-sessions-kit-install}
git check-ref-format --branch "$branch" >/dev/null 2>&1 || die "invalid branch name '$branch'"

esc() { printf '%s' "$1" | sed 's/[|&\\]/\\&/g'; }
render() { # src -> stdout
  sed -e "s|{{MAIN}}|$(esc "$main")|g" -e "s|{{REPO}}|$(esc "$repo")|g" \
    -e "s|{{REMOTE}}|$(esc "${remote:-origin}")|g" -e "s|{{TZ}}|$(esc "$tz")|g" "$1"
}

tmp=$(mktemp -d)
wd="" created_branch=0
cleanup() {
  if ((!here)) && [ -n "$wd" ] && [ -d "$wd" ]; then
    git -C "$top" worktree remove --force "$wd" >/dev/null 2>&1 || true
    if ((created_branch)) && [ -n "${keep_branch:-}" ] && ((!keep_branch)); then
      git -C "$top" branch -D "$branch" >/dev/null 2>&1 || true
    fi
  fi
  rm -rf "$tmp"
}
keep_branch=0
trap cleanup EXIT

# --- where to install --------------------------------------------------------
if ((here)); then
  wd=$top
  cur=$(git -C "$wd" symbolic-ref --quiet --short HEAD) || die "--here needs a checked-out branch"
  [ "$cur" != "$main" ] || die "--here: $wd is on $main; install on a branch (or drop --here)"
  [ -z "$(git -C "$wd" status --porcelain)" ] || die "--here: $wd has uncommitted changes; commit or stash them first"
  branch=$cur
else
  # A temporary worktree, so the repo's own checkout never changes branch.
  wd="$tmp/wt"
  if [ -n "$remote" ]; then
    # Detached: build on the install branch if an earlier run pushed it (its PR is
    # pending), else on main; the result is pushed as HEAD:<branch>, no local branch.
    base="$remote/$main"
    git -C "$top" show-ref --quiet --verify "refs/remotes/$remote/$main" || base=$main
    git -C "$top" show-ref --quiet --verify "refs/remotes/$remote/$branch" && base="$remote/$branch"
    git -C "$top" worktree add --quiet --detach "$wd" "$base"
  elif git -C "$top" show-ref --quiet --verify "refs/heads/$branch"; then
    git -C "$top" worktree add --quiet "$wd" "$branch" 2>"$tmp/err" ||
      die "cannot check out $branch in a temporary worktree: $(cat "$tmp/err")"
  else
    git -C "$top" worktree add --quiet --no-track -b "$branch" "$wd" "$main"
    created_branch=1
  fi
fi

echo "sessions-kit -> $repo ($top), main branch $main, remote ${remote:-none}, branch $branch$( ((dry)) && echo ', dry run')"

# --- kit files ---------------------------------------------------------------
added=() unchanged=() kept=() replaced=() changed_paths=()
show_diff() { # existing new label
  # diff exits 1 when the files differ; keep it from ending the script (set -e, pipefail).
  diff -u --label "repo: $3" --label "kit:  $3" "$1" "$2" >"$tmp/diff" || true
  sed -n '1,40s/^/      /p' "$tmp/diff"
  local n
  n=$(wc -l <"$tmp/diff")
  ((n <= 40)) || echo "      ... ($((n - 40)) more diff lines)"
}
while IFS= read -r rel; do
  src="$kit/$rel" dst="$wd/$rel"
  render "$src" >"$tmp/rendered"
  if [ -x "$src" ]; then mode=755; else mode=644; fi
  if [ ! -e "$dst" ] && [ ! -L "$dst" ]; then
    added+=("$rel")
    if ((!dry)); then
      mkdir -p "$(dirname "$dst")" && cp "$tmp/rendered" "$dst" && chmod "$mode" "$dst"
    fi
    changed_paths+=("$rel")
    continue
  fi
  same_mode=1
  if [ "$mode" = 755 ] && [ ! -x "$dst" ]; then same_mode=0; fi
  if [ "$mode" = 644 ] && [ -x "$dst" ]; then same_mode=0; fi
  if cmp -s "$tmp/rendered" "$dst" && ((same_mode)); then
    unchanged+=("$rel")
  elif [ "$rel" = scripts/session/config.sh ]; then
    unchanged+=("$rel (repo settings, kept as they are)")
  elif ((force)); then
    replaced+=("$rel")
    if ((!dry)); then
      if ! git -C "$wd" ls-files --error-unmatch -- "$rel" >/dev/null 2>&1; then cp -p "$dst" "$dst.bak"; fi
      cp "$tmp/rendered" "$dst" && chmod "$mode" "$dst"
    fi
    changed_paths+=("$rel")
  else
    kept+=("$rel")
    echo "  kept $rel: it differs from the kit (merge by hand, or re-run with --force):"
    if cmp -s "$tmp/rendered" "$dst"; then echo "      (only the executable bit differs)"; else show_diff "$dst" "$tmp/rendered" "$rel"; fi
  fi
done < <(cd "$kit" && find . -type f | sed 's|^\./||' | LC_ALL=C sort)

# --- CLAUDE.md ---------------------------------------------------------------
render "$templates/claude-md-working-method.md" >"$tmp/block"
claude_md="$wd/CLAUDE.md" claude_note=""
begin='<!-- sessions-kit:begin' end='<!-- sessions-kit:end -->'
if [ ! -f "$claude_md" ]; then
  claude_note="created with the Working method section"
  if ((!dry)); then
    { printf '# CLAUDE.md\n\nInstructions for Claude Code in this repository.\n\n'; cat "$tmp/block"; } >"$claude_md"
  fi
  changed_paths+=(CLAUDE.md)
elif grep -qF -- "$begin" "$claude_md"; then
  awk -v b="$begin" -v e="$end" 'index($0, b) == 1 { on = 1 } on { print } on && index($0, e) == 1 { exit }' "$claude_md" >"$tmp/current-block"
  if cmp -s "$tmp/current-block" "$tmp/block"; then
    claude_note="unchanged (Working method section is current)"
  elif ((force)); then
    claude_note="Working method section replaced (--force)"
    if ((!dry)); then
      awk -v b="$begin" -v e="$end" -v f="$tmp/block" '
        index($0, b) == 1 { skip = 1; while ((getline l < f) > 0) print l; next }
        skip && index($0, e) == 1 { skip = 0; next }
        !skip { print }' "$claude_md" >"$tmp/claude.new" && cat "$tmp/claude.new" >"$claude_md"
    fi
    changed_paths+=(CLAUDE.md)
  else
    claude_note="kept: its Working method section differs from the kit (re-run with --force to replace it)"
    show_diff "$tmp/current-block" "$tmp/block" "CLAUDE.md (Working method)"
  fi
else
  claude_note="Working method section appended"
  if ((!dry)); then
    { [ -z "$(tail -c 1 "$claude_md")" ] || echo; echo; cat "$tmp/block"; } >>"$claude_md"
  fi
  changed_paths+=(CLAUDE.md)
fi

# --- plan branch -------------------------------------------------------------
plan_note=""
make_plan_commit() {
  local blob tree
  render "$templates/plan-README.md" >"$tmp/plan-README.md"
  blob=$(git -C "$top" hash-object -w "$tmp/plan-README.md")
  tree=$(printf '100644 blob %s\tREADME.md\n' "$blob" | git -C "$top" mktree)
  git -C "$top" commit-tree "$tree" -m "plan: start the sessions-kit planning channel"
}
if [ -n "$remote" ]; then
  if git -C "$top" ls-remote --exit-code --heads "$remote" plan >/dev/null 2>&1; then
    plan_note="exists on $remote, unchanged"
  elif ((dry)); then
    plan_note="would create the orphan branch with a README and push it to $remote"
  else
    c=$(make_plan_commit)
    git -C "$top" push --quiet "$remote" "$c:refs/heads/plan" || die "cannot push the plan branch to $remote"
    git -C "$top" fetch --quiet "$remote" "+refs/heads/plan:refs/remotes/$remote/plan" || true
    plan_note="created (orphan, README only) and pushed to $remote"
  fi
elif git -C "$top" show-ref --quiet --verify refs/heads/plan; then
  plan_note="exists locally, unchanged (no remote)"
elif ((dry)); then
  plan_note="would create it locally (no remote)"
else
  git -C "$top" update-ref refs/heads/plan "$(make_plan_commit)"
  plan_note="created locally (no remote: push it once there is one)"
fi

# --- summary -----------------------------------------------------------------
for f in "${added[@]}"; do echo "  added      $f"; done
for f in "${replaced[@]}"; do echo "  replaced   $f (--force)"; done
for f in "${unchanged[@]}"; do echo "  unchanged  $f"; done
for f in "${kept[@]}"; do echo "  kept       $f (differs, see above)"; done
echo "  CLAUDE.md  $claude_note"
echo "  plan       $plan_note"
echo "Files: ${#added[@]} added, ${#replaced[@]} replaced, ${#unchanged[@]} unchanged, ${#kept[@]} kept."

if ((${#changed_paths[@]} == 0)); then
  echo "Nothing to change in $repo."
  exit 0
fi
if ((dry)); then
  echo "Dry run: would commit ${#changed_paths[@]} paths on $branch$( ((here)) || echo ", push it and open a PR into $main")."
  exit 0
fi

git -C "$wd" add -- "${changed_paths[@]}"
{
  echo "Install sessions-kit (parallel Claude Code sessions channel)"
  echo
  echo "Added: ${#added[@]}, replaced: ${#replaced[@]}, kept as they were: ${#kept[@]}. CLAUDE.md: $claude_note."
  ((${#kept[@]})) && printf 'Kept (differ from the kit): %s\n' "${kept[*]}"
  true
} >"$tmp/msg"
git -C "$wd" commit --quiet -F "$tmp/msg"
sha=$(git -C "$wd" rev-parse --short HEAD)
keep_branch=1

if ((here)); then
  echo "Committed $sha on $branch in $wd. Push it and open the PR yourself:"
  echo "  git -C $wd push -u ${remote:-<remote>} $branch && gh pr create --base $main --head $branch"
  exit 0
fi
if [ -z "$remote" ]; then
  echo "Committed $sha on local branch $branch (no remote, nothing pushed)."
  exit 0
fi
git -C "$wd" push --quiet "$remote" "HEAD:refs/heads/$branch" || die "commit $sha could not be pushed to $remote/$branch"
git -C "$top" fetch --quiet "$remote" "+refs/heads/$branch:refs/remotes/$remote/$branch" || true
title="Install sessions-kit"
body="Installs sessions-kit: parallel Claude Code sessions, one worktree each, with a plan-branch channel. See docs/sessions.md.

$(sed -n '3,$p' "$tmp/msg")"
pr_cmd="gh pr create --base $main --head $branch --title \"$title\""
if ((no_pr)); then
  echo "Committed $sha on $branch and pushed. Open the PR with: $pr_cmd"
elif ! command -v gh >/dev/null 2>&1 || ! (cd "$top" && gh repo view --json name >/dev/null 2>&1); then
  echo "Committed $sha on $branch and pushed. No GitHub repo reachable with gh; open the PR with: $pr_cmd"
else
  open=$(cd "$top" && gh pr list --head "$branch" --state open --json number --jq 'length' 2>/dev/null || echo 0)
  if [ "${open:-0}" != 0 ]; then
    echo "Committed $sha on $branch and pushed; its PR is already open."
  else
    url=$(cd "$top" && gh pr create --base "$main" --head "$branch" --title "$title" --body "$body") ||
      die "pushed $branch, but gh pr create failed. Run: $pr_cmd"
    echo "Committed $sha on $branch, pushed, PR: $url"
  fi
fi
