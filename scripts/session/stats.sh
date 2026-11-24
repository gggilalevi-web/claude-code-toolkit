#!/usr/bin/env bash
# Session duration stats from measured history (sessions-kit).
#
#   scripts/session/stats.sh [--no-write] [--limit N]   (N most recent PRs, default 1000; 0 = all)
#
# For every merged PR into the main branch whose head branch is s/<name>, records:
#   name, pr, claimed (first commit on the branch), pr_opened, merged,
#   files and lines changed (additions + deletions), and the Lane:, Size: and
#   Estimate: lines of the session's prompt on plan (prompts/<date>/<N>.md), when present.
#   work_h   = claimed -> pr_opened
#   review_h = pr_opened -> merged
#   size     = the prompt's Size: (S|M|L), else by changed lines: S < 300, M 300-1499, L 1500+
# and writes them to stats/sessions.tsv on the plan branch (rows are refreshed by PR
# number, rows of older PRs are kept; nothing is committed when nothing changed).
# --no-write only prints.
#
# Then prints, per lane x size: n, median, p25 and p75 of work_h, and the median
# review_h; spans over 10 h count as overnight waits and are left out of those
# numbers (shown as "excl"). Last, estimate vs actual for every session whose
# prompt had an Estimate:, and the median actual/estimate ratio (planner bias).
#
# Needs git and gh (logged in); gh's built-in --jq does the JSON, no jq needed.
set -euo pipefail

die() {
  echo "stats.sh: $*" >&2
  exit 1
}

write=1 limit=1000
while (($#)); do
  case $1 in
  --no-write) write=0 && shift ;;
  --limit)
    (($# >= 2)) && [[ $2 =~ ^[0-9]+$ ]] || die "--limit needs a number"
    limit=$2
    shift 2
    ;;
  -h | --help) sed -n '2,23p' "$0" | sed 's/^# \{0,1\}//' && exit 0 ;;
  *) die "unknown argument $1 (usage: scripts/session/stats.sh [--no-write] [--limit N])" ;;
  esac
done

command -v gh >/dev/null 2>&1 || die "needs the GitHub CLI (gh), logged in"
root=$(git rev-parse --show-toplevel 2>/dev/null) || die "run this inside the repo"
cd "$root"
SESSIONS_MAIN_BRANCH=main SESSIONS_REMOTE=origin
# shellcheck source=/dev/null
[ -f scripts/session/config.sh ] && . scripts/session/config.sh
main=$SESSIONS_MAIN_BRANCH remote=$SESSIONS_REMOTE
plan="refs/remotes/$remote/plan"
tsv_path=stats/sessions.tsv
over_h=10
header=$'name\tpr\tclaimed\tpr_opened\tmerged\tfiles\tlines\tlane\tsize\tsize_from\testimate_h\twork_h\treview_h'

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# --- merged session PRs ------------------------------------------------------
# GraphQL directly: `gh pr list --json commits` asks for too many nodes on a big repo.
# claimed = the author date of the PR's first commit (the claim commit).
slug=$(gh repo view --json owner,name --jq '.owner.login + " " + .name' 2>/dev/null) ||
  die "gh repo view failed (logged in? a GitHub remote?)"
read -r owner name_ <<<"$slug"
query='query($owner: String!, $repo: String!, $endCursor: String) {
  repository(owner: $owner, name: $repo) {
    pullRequests(states: MERGED, first: 100, after: $endCursor) {
      pageInfo { hasNextPage endCursor }
      nodes { number headRefName baseRefName createdAt mergedAt additions deletions changedFiles
              commits(first: 1) { nodes { commit { authoredDate } } } }
    }
  }
}'
gh api graphql --paginate -F owner="$owner" -F repo="$name_" -f query="$query" \
  --jq '.data.repository.pullRequests.nodes[]
        | select((.headRefName | test("^s/[a-z0-9-]+$")) and .baseRefName == "'"$main"'")
        | [(.headRefName | ltrimstr("s/")), .number,
           (.commits.nodes[0].commit.authoredDate // .createdAt),
           .createdAt, .mergedAt, .changedFiles, (.additions + .deletions)] | @tsv' \
  >"$tmp/prs.tsv" || die "gh api graphql failed (logged in? a GitHub remote?)"
((limit == 0)) || { sort -t$'\t' -k2,2nr "$tmp/prs.tsv" | head -n "$limit" >"$tmp/prs.lim" && mv "$tmp/prs.lim" "$tmp/prs.tsv"; }

# --- prompt headers on plan --------------------------------------------------
# "name<TAB>lane<TAB>size<TAB>estimate" from each prompt's header (the lines up to
# the first blank line); when one name has several prompts, the latest date wins.
git fetch --quiet "$remote" "+refs/heads/plan:$plan" 2>/dev/null || true
: >"$tmp/prompts.tsv"
if git rev-parse --quiet --verify "$plan" >/dev/null; then
  git ls-tree -r --name-only "$plan" prompts 2>/dev/null | grep -E '^prompts/[0-9]{4}-[0-9]{2}-[0-9]{2}/[^/]+\.md$' | LC_ALL=C sort |
    while IFS= read -r path; do
      git show "$plan:$path" 2>/dev/null | awk '
        { sub(/\r$/, "") }
        /^[ \t]*$/ { exit }
        { p = index($0, ":"); if (p < 2) next
          key = substr($0, 1, p - 1); val = substr($0, p + 1); gsub(/^[ \t]+|[ \t]+$/, "", val)
          if (!(key in v)) v[key] = val }
        END {
          name = v["Session"]; if (name == "") exit
          lane = v["Lane"]; split(lane, w, /[ \t(;,]+/); lane = w[1]
          size = toupper(v["Size"]); if (size !~ /^[SML]$/) size = ""
          est = v["Estimate"]; sub(/[ \t]*h(ours?)?$/, "", est); if (est !~ /^[0-9]+(\.[0-9]+)?$/) est = ""
          print name "\t" (lane == "" ? "-" : lane) "\t" size "\t" est
        }'
    done | awk -F'\t' '{ row[$1] = $0 } END { for (k in row) print row[k] }' >"$tmp/prompts.tsv"
fi

# --- join, compute hours -----------------------------------------------------
cut -f3,4,5 "$tmp/prs.tsv" | tr '\t' '\n' | { [ -s "$tmp/prs.tsv" ] && date -f - +%s || true; } >"$tmp/epochs" ||
  die "cannot parse PR timestamps (needs GNU date)"
awk -F'\t' -v OFS='\t' '
  FILENAME == ARGV[1] { lane[$1] = $2; size[$1] = $3; est[$1] = $4; next }
  FILENAME == ARGV[2] { ep[++ne] = $1; next }
  { i++; c = ep[3 * i - 2]; o = ep[3 * i - 1]; m = ep[3 * i]
    name = $1; lines = $7 + 0
    l = (name in lane) ? lane[name] : "-"
    s = (name in size) ? size[name] : ""
    from = "prompt"
    if (s == "") { from = "lines"; s = lines < 300 ? "S" : (lines < 1500 ? "M" : "L") }
    e = (name in est && est[name] != "") ? est[name] : "-"
    print name, $2, $3, $4, $5, $6, lines, l, s, from, e, sprintf("%.2f", (o - c) / 3600), sprintf("%.2f", (m - o) / 3600) }
' "$tmp/prompts.tsv" "$tmp/epochs" "$tmp/prs.tsv" >"$tmp/new.tsv"

# --- merge with the rows already on plan (refresh by PR number) --------------
git show "$plan:$tsv_path" >"$tmp/old.tsv" 2>/dev/null || : >"$tmp/old.tsv"
build() {
  {
    echo "$header"
    awk -F'\t' 'FNR == 1 && $1 == "name" { next } { row[$2] = $0 } END { for (k in row) print row[k] }' \
      "$tmp/old.tsv" "$tmp/new.tsv" | sort -t$'\t' -k2,2n
  } >"$tmp/sessions.tsv"
}
build

# --- write to plan -----------------------------------------------------------
if ((write)); then
  for attempt in 1 2; do
    if [ -s "$tmp/old.tsv" ] && cmp -s "$tmp/old.tsv" "$tmp/sessions.tsv"; then
      echo "plan:$tsv_path is up to date ($(($(wc -l <"$tmp/sessions.tsv") - 1)) sessions)" >&2
      break
    fi
    blob=$(git hash-object -w "$tmp/sessions.tsv")
    export GIT_INDEX_FILE="$tmp/index"
    rm -f "$GIT_INDEX_FILE"
    parent=()
    if git rev-parse --quiet --verify "$plan" >/dev/null; then
      git read-tree "$plan"
      parent=(-p "$plan")
    else
      git read-tree --empty
    fi
    git update-index --add --cacheinfo "100644,$blob,$tsv_path"
    tree=$(git write-tree)
    unset GIT_INDEX_FILE
    commit=$(git commit-tree "$tree" "${parent[@]}" -m "stats: refresh $tsv_path ($(($(wc -l <"$tmp/sessions.tsv") - 1)) sessions)")
    if git push --quiet "$remote" "$commit:refs/heads/plan" 2>"$tmp/push.err"; then
      git update-ref "$plan" "$commit"
      echo "wrote plan:$tsv_path ($(($(wc -l <"$tmp/sessions.tsv") - 1)) sessions)" >&2
      break
    fi
    ((attempt == 1)) || die "cannot push plan: $(cat "$tmp/push.err")"
    # Someone pushed plan meanwhile: merge with their version and try once more.
    git fetch --quiet "$remote" "+refs/heads/plan:$plan" || die "cannot fetch plan"
    git show "$plan:$tsv_path" >"$tmp/old.tsv" 2>/dev/null || : >"$tmp/old.tsv"
    build
  done
fi

# --- summary -----------------------------------------------------------------
awk -F'\t' -v over="$over_h" '
  function sortv(a, n,   i, j, t) { for (i = 2; i <= n; i++) { t = a[i]; for (j = i - 1; j >= 1 && a[j] > t; j--) a[j + 1] = a[j]; a[j + 1] = t } }
  function q(a, n, p,   h, lo) { if (n == 0) return "-"; h = (n - 1) * p + 1; lo = int(h); return (lo >= n) ? a[n] : a[lo] + (h - lo) * (a[lo + 1] - a[lo]) }
  function f(x) { return x == "-" ? "-" : sprintf("%.1f", x) }
  NR == 1 { next }
  { for (pass = 1; pass <= 3; pass++) {
      k = pass == 1 ? $8 SUBSEP $9 : (pass == 2 ? "all" SUBSEP $9 : "all" SUBSEP "all"); keys[k] = 1
      if ($12 + 0 > over) wx[k]++; else { nw[k]++; w[k, nw[k]] = $12 + 0 }
      if ($13 + 0 > over) rx[k]++; else { nr[k]++; r[k, nr[k]] = $13 + 0 }
      total[k]++
    }
    if ($11 != "-" && $11 + 0 > 0) { ne++; en[ne] = $1; ee[ne] = $11 + 0; ea[ne] = $12 + 0 }
  }
  END {
    if (NR <= 1) { print "No merged s/<name> PRs found."; exit }
    printf "Sessions: %d merged. Hours; spans over %d h are left out (excl).\n\n", NR - 1, over
    printf "%-12s %-4s %4s %8s %6s %6s %9s %5s\n", "lane", "size", "n", "work med", "p25", "p75", "review med", "excl"
    n = 0; for (k in keys) order[++n] = k
    for (i = 2; i <= n; i++) { t = order[i]; for (j = i - 1; j >= 1 && order[j] > t; j--) order[j + 1] = order[j]; order[j + 1] = t }
    for (i = 1; i <= n; i++) {
      k = order[i]; split(k, kk, SUBSEP)
      if (kk[1] == "all") continue
      line(k, kk)
    }
    for (i = 1; i <= n; i++) { k = order[i]; split(k, kk, SUBSEP); if (kk[1] == "all") line(k, kk) }
    if (ne) {
      printf "\nEstimate vs actual (work_h):\n%-28s %8s %8s %7s\n", "session", "estimate", "actual", "ratio"
      for (i = 1; i <= ne; i++) {
        ratio[i] = ee[i] > 0 ? ea[i] / ee[i] : 0
        printf "%-28s %8.1f %8.1f %6.2fx%s\n", en[i], ee[i], ea[i], ratio[i], (ea[i] > over ? "  (overnight, not in bias)" : "")
      }
      m = 0; for (i = 1; i <= ne; i++) if (ea[i] <= over) bias[++m] = ratio[i]
      sortv(bias, m)
      if (m) printf "Planner bias: actual is %.2fx the estimate (median over %d sessions; >1 = estimates too low).\n", q(bias, m, 0.5), m
    } else print "\nNo prompt had an Estimate: line yet."
  }
  function line(k, kk,   a, b, i, nn, mm) {
    nn = nw[k] + 0; for (i = 1; i <= nn; i++) a[i] = w[k, i]; sortv(a, nn)
    mm = nr[k] + 0; for (i = 1; i <= mm; i++) b[i] = r[k, i]; sortv(b, mm)
    printf "%-12s %-4s %4d %8s %6s %6s %9s %5d\n", kk[1], kk[2], total[k], f(q(a, nn, 0.5)), f(q(a, nn, 0.25)), f(q(a, nn, 0.75)), f(q(b, mm, 0.5)), wx[k] + rx[k]
  }
' "$tmp/sessions.tsv"
