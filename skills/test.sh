#!/usr/bin/env bash
# Offline checks for every skill folder here. Exit 1 on any failure.
#   1. SKILL.md frontmatter: starts with ---, has name and description only as known keys,
#      name is lowercase-hyphen, <= 64 chars and matches the folder, description <= 200 chars
#   2. relative markdown links in all *.md files here resolve
#   3. no personal paths, emails or session URLs
#   4. install.sh packages a ZIP with the skill folder at its root
set -u
HERE="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
cd "$HERE"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
fail=0
ok()  { echo "ok   $*"; }
bad() { echo "FAIL $*"; fail=1; }

echo "== frontmatter"
n=0
for f in */SKILL.md; do
  [ -e "$f" ] || continue
  n=$((n + 1))
  dir="${f%/SKILL.md}"
  if out="$(python3 - "$f" "$dir" 2>&1 <<'PY'
import re, sys
path, folder = sys.argv[1], sys.argv[2]
text = open(path, encoding="utf-8").read()
m = re.match(r"---\n(.*?)\n---\n", text, re.S)
if not m:
    sys.exit("no --- frontmatter block at the top")
fields = {}
for line in m.group(1).splitlines():
    if not line.strip():
        continue
    k, sep, v = line.partition(":")
    if not sep or not re.fullmatch(r"[a-z_-]+", k):
        sys.exit(f"bad line: {line!r}")
    fields[k] = v.strip().strip('"').strip("'")
unknown = set(fields) - {"name", "description", "license", "dependencies"}
if unknown:
    sys.exit(f"unknown keys: {sorted(unknown)}")
name, desc = fields.get("name", ""), fields.get("description", "")
if not re.fullmatch(r"[a-z0-9]+(-[a-z0-9]+)*", name) or len(name) > 64:
    sys.exit(f"name {name!r}: lowercase letters, digits, hyphens, max 64")
if name != folder:
    sys.exit(f"name {name!r} != folder {folder!r}")
if not desc or len(desc) > 200 or "<" in desc or ">" in desc:
    sys.exit(f"description: 1-200 chars, no angle brackets (has {len(desc)})")
print(f"name={name}, description {len(desc)} chars")
PY
  )"; then ok "$f: $out"; else bad "$f: $out"; fi
done
[ "$n" -gt 0 ] || bad "no */SKILL.md found"

echo "== links"
if out="$(python3 - <<'PY'
import glob, os, re, sys
bad = 0
for md in glob.glob("**/*.md", recursive=True):
    text = re.sub(r"```.*?```", "", open(md, encoding="utf-8").read(), flags=re.S)
    for target in re.findall(r"\]\(([^)\s]+)\)", text):
        if re.match(r"[a-z]+:", target) or target.startswith("#"):
            continue
        p = os.path.normpath(os.path.join(os.path.dirname(md), target.split("#")[0]))
        if not os.path.exists(p):
            print(f"{md}: {target} -> {p} missing"); bad = 1
sys.exit(bad)
PY
)"; then ok "relative links resolve"; else bad "$out"; fi

echo "== scrub"
if grep -rnE '/home/[a-z]|/Users/[A-Za-z]|claude\.ai/code/session|[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+\.[a-z]{2,}' \
     --include='*.md' . | grep -v 'noreply@'; then
  bad "personal path, session URL or email above"
else ok "no personal paths, session URLs or emails"; fi

echo "== install.sh"
if [ -n "${SKILLS_TEST_NO_INSTALL:-}" ]; then echo "skip (called from install.sh)"
elif "$HERE/install.sh" "$TMP/out" >/dev/null 2>"$TMP/err"; then
  for f in */SKILL.md; do
    name="${f%/SKILL.md}"
    if python3 -c 'import sys, zipfile; sys.exit(sys.argv[2] not in zipfile.ZipFile(sys.argv[1]).namelist())' \
         "$TMP/out/$name.zip" "$name/SKILL.md" 2>/dev/null; then
      ok "$name.zip has $name/SKILL.md at its root"
    else bad "$name.zip missing or wrong layout"; fi
  done
else bad "install.sh failed: $(cat "$TMP/err")"; fi

[ "$fail" -eq 0 ] && echo "All checks passed." || echo "Some checks failed."
exit "$fail"
