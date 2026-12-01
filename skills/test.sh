#!/usr/bin/env bash
# Offline checks for every skill folder here. Exit 1 on any failure.
#   1. SKILL.md frontmatter: starts with ---, has name and description only as known keys,
#      name is lowercase-hyphen, <= 64 chars and matches the folder, description <= 200 chars
#   2. relative markdown links in all *.md files here resolve
#   3. scrub: no home paths, emails other than noreply, chat URLs, IP addresses or tokens
#   4. project-docs/templates/prd.md is the project-prd skill's PRD template, byte for byte
#   5. every "<name> skill" a SKILL.md mentions exists here
#   6. install.sh packages one ZIP per skill, the skill folder at its root and nothing else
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
    v = v.strip()
    if ": " in v and not (len(v) > 1 and v[0] == v[-1] and v[0] in "\"'"):
        sys.exit(f"{k}: a value with ': ' must be quoted (invalid YAML otherwise)")
    fields[k] = v.strip('"').strip("'")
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
# Private markers, as patterns only: home paths, emails other than noreply, claude.ai
# session/chat/project URLs, IPv4 addresses (loopback and 0.0.0.0 allowed), token prefixes.
# The allowed forms are blanked out first, so a marker on the same line is still found.
scrub='/home/[a-z]|/Users/[A-Za-z]|claude\.ai/(code/session|chat/|project/)|[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+\.[a-z]{2,}|(^|[^0-9.])([0-9]{1,3}\.){3}[0-9]{1,3}(\.?([^0-9.]|$))|gh[pousr]_[A-Za-z0-9]{10,}|github_pat_|sk-ant-|xox[abp]-|AKIA[0-9A-Z]{12}'
allowed='[A-Za-z0-9._%+-]*noreply@[A-Za-z0-9.-]+|git@github\.com|127\.0\.0\.1|0\.0\.0\.0'
if grep -rnIE "$scrub" --exclude=test.sh --exclude='*.zip' . | sed -E "s/$allowed/_/g" | grep -E "$scrub"; then
  bad "private marker above (home path, email, chat URL, IP address or token)"
else ok "no home paths, emails, chat URLs, IP addresses or tokens"; fi

echo "== PRD template"
# project-docs/templates/prd.md is the project-prd skill's general PRD template, byte for byte.
tpl="$HERE/../project-docs/templates/prd.md"
if [ ! -f "$tpl" ]; then echo "skip (no project-docs next to skills)"
elif python3 - "project-prd/SKILL.md" "$tpl" <<'PY2'
import re, sys
skill, tpl = sys.argv[1], sys.argv[2]
parts = open(skill, "rb").read().split(b"## 5. General PRD template", 1)
if len(parts) < 2:
    sys.exit("no '## 5. General PRD template' section")
m = re.search(rb"```markdown\n(.*?)\n```\n", parts[1], re.S)
if not m:
    sys.exit("no ```markdown block in section 5")
sys.exit(0 if m.group(1) + b"\n" == open(tpl, "rb").read() else "differs")
PY2
then ok "project-docs/templates/prd.md = project-prd's general PRD template"
else bad "project-docs/templates/prd.md differs from the template in project-prd/SKILL.md section 5"; fi

echo "== cross-references"
# Every skill a SKILL.md names ("the data-model skill", "the stack-decision and data-model
# skills") is a skill folder here. Hyphenated adjectives that aren't skill names are ignored.
if out="$(python3 - 2>&1 <<'PY2'
import glob, os, re, sys
name = r"[a-z]+(?:-[a-z]+)+"
ignore = {"read-only", "built-in", "per-milestone", "plan-first"}
seen, missing = set(), set()
for md in glob.glob("*/SKILL.md"):
    text = open(md, encoding="utf-8").read()
    for m in re.finditer(rf"`?({name})`?((?:,? (?:and|or) `?{name}`?)*) skills?\b", text):
        for n in re.findall(name, m.group(1) + m.group(2)):
            if n in ignore:
                continue
            seen.add(n)
            if not os.path.isfile(os.path.join(n, "SKILL.md")):
                missing.add(f"{n} (in {md})")
if missing:
    sys.exit("named but missing: " + ", ".join(sorted(missing)))
print(" ".join(sorted(seen)))
PY2
)"; then ok "named skills exist: $out"; else bad "$out"; fi

echo "== install.sh"
if [ -n "${SKILLS_TEST_NO_INSTALL:-}" ]; then echo "skip (called from install.sh)"
elif "$HERE/install.sh" "$TMP/out" >/dev/null 2>"$TMP/err"; then
  for f in */SKILL.md; do
    name="${f%/SKILL.md}"
    if python3 -c '
import sys, zipfile
names = zipfile.ZipFile(sys.argv[1]).namelist()
sys.exit(sys.argv[2] + "/SKILL.md" not in names or any(not n.startswith(sys.argv[2] + "/") for n in names))' \
         "$TMP/out/$name.zip" "$name" 2>/dev/null; then
      ok "$name.zip has $name/SKILL.md at its root, nothing else"
    else bad "$name.zip missing or wrong layout"; fi
  done
  n_zip=$(find "$TMP/out" -name '*.zip' | wc -l)
  [ "$n_zip" -eq "$n" ] && ok "$n_zip ZIPs for $n skills" || bad "$n_zip ZIPs for $n skills"
else bad "install.sh failed: $(cat "$TMP/err")"; fi

[ "$fail" -eq 0 ] && echo "All checks passed." || echo "Some checks failed."
exit "$fail"
