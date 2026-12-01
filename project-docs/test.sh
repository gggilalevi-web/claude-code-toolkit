#!/usr/bin/env bash
# Self-test for project-docs, offline. Exit 1 on any failure.
#   1. install.sh adds every template to an empty repo, keeps existing files untouched,
#      adds nothing on a second run, changes nothing with --dry-run, refuses bad arguments
#   2. the templates: each has a title, prd.md has the Hebrew glossary section and table, erd.md
#      has a Mermaid erDiagram and the data-model skill's sections, stack.md the stack-decision
#      skill's sections, and none holds personal paths, emails or session URLs
set -u
HERE="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
fail=0
ok() { echo "ok   $*"; }
bad() {
  echo "FAIL $*"
  fail=1
}
n_tpl=$(find "$HERE/templates" -name '*.md' | wc -l)

echo "== install.sh"
R="$TMP/repo"
mkdir -p "$R"
out=$("$HERE/install.sh" "$R" --dry-run) || bad "--dry-run failed"
[ ! -e "$R/docs" ] && ok "--dry-run creates nothing" || bad "--dry-run created docs/"
grep -q "^$n_tpl added, 0 kept" <<<"$out" && ok "--dry-run reports $n_tpl to add" || bad "--dry-run output: $out"

mkdir -p "$R/docs"
echo "my own prd" >"$R/docs/prd.md"
echo "sessions doc" >"$R/docs/sessions.md"
out=$("$HERE/install.sh" "$R") || bad "install failed"
[ "$(cat "$R/docs/prd.md")" = "my own prd" ] && ok "existing prd.md kept as it was" || bad "prd.md overwritten"
[ "$(cat "$R/docs/sessions.md")" = "sessions doc" ] && ok "unrelated docs/ files untouched" || bad "sessions.md changed"
grep -q '^kept   docs/prd.md' <<<"$out" && ok "reports prd.md as kept" || bad "no kept line: $out"
grep -q "^$((n_tpl - 1)) added, 1 kept" <<<"$out" && ok "reports $((n_tpl - 1)) added, 1 kept" || bad "summary: $out"
for f in "$HERE"/templates/*.md; do
  b=$(basename "$f")
  [ "$b" = prd.md ] && continue
  cmp -s "$f" "$R/docs/$b" && ok "added docs/$b" || bad "docs/$b missing or different"
done

out=$("$HERE/install.sh" "$R") || bad "second run failed"
grep -q "^0 added, $n_tpl kept" <<<"$out" && ok "second run adds nothing" || bad "second run: $out"

mkdir -p "$TMP/r2/docs" && ln -s "$TMP/nonexistent" "$TMP/r2/docs/erd.md"
"$HERE/install.sh" "$TMP/r2" >/dev/null || bad "run with a dangling link failed"
[ -L "$TMP/r2/docs/erd.md" ] && [ ! -e "$TMP/nonexistent" ] &&
  ok "a dangling symlink in docs/ is kept, not written through" || bad "symlink replaced or followed"

mkdir -p "$TMP/r3" && echo x >"$TMP/r3/docs"
for args in "" "$TMP/nope" "$TMP/r3" "--bogus $R" "$R $R"; do
  # shellcheck disable=SC2086
  if "$HERE/install.sh" $args >/dev/null 2>&1; then bad "accepted '${args//$TMP/<tmp>}'"; else ok "refused '${args//$TMP/<tmp>}'"; fi
done

echo "== templates"
for f in "$HERE"/templates/*.md; do
  head -n 1 "$f" | grep -q '^# ' && ok "$(basename "$f") has a title" || bad "$(basename "$f") has no '# ' title"
done
grep -q '^## 1. מילון מונחים' "$HERE/templates/prd.md" && grep -q '^| מונח | שם בקוד | משמעות |' "$HERE/templates/prd.md" &&
  ok "prd.md has the glossary section and table" || bad "prd.md: no glossary section or table"
for h in '## 1. Overview' '## 2. Diagram' '## 7. Access (RLS and roles)' '## 9. Coverage map'; do
  grep -qF "$h" "$HERE/templates/erd.md" && ok "erd.md has '$h'" || bad "erd.md: no '$h'"
done
for h in '## 3. Stack' '## 7. Versions' '## 9. Changes'; do
  grep -qF "$h" "$HERE/templates/stack.md" && ok "stack.md has '$h'" || bad "stack.md: no '$h'"
done
grep -q '^erDiagram' "$HERE/templates/erd.md" && grep -q '^```mermaid' "$HERE/templates/erd.md" &&
  ok "erd.md has a Mermaid erDiagram" || bad "erd.md: no Mermaid erDiagram"
if grep -rnE '/home/[a-z]|/Users/[a-z]|[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[a-z]{2,}|claude\.ai/code/session' "$HERE" --include='*.md'; then
  bad "personal path, email or session URL above"
else ok "no personal paths, emails or session URLs"; fi

echo
if ((fail)); then
  echo "FAILED"
  exit 1
fi
echo "all passed"
