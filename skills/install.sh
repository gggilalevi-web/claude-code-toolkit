#!/usr/bin/env bash
# Packages each skill folder (one with a SKILL.md) as <name>.zip for upload to claude.ai.
# The ZIP holds the skill folder at its root, as the upload expects.
# Usage: ./install.sh [OUT_DIR]   (default: this folder; *.zip is git-ignored here)
# claude.ai skills can't be installed from a script; upload each ZIP by hand (see README.md).
set -euo pipefail
HERE="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
OUT="$(mkdir -p "${1:-$HERE}" && cd "${1:-$HERE}" && pwd)"
command -v python3 >/dev/null || { echo "Missing: python3. Install it and run again."; exit 1; }
SKILLS_TEST_NO_INSTALL=1 "$HERE/test.sh" >/dev/null || { echo "test.sh failed; run it to see why. Nothing packaged."; exit 1; }
cd "$HERE"
for skill in */SKILL.md; do
  name="${skill%/SKILL.md}"
  rm -f "$OUT/$name.zip"
  python3 - "$name" "$OUT/$name.zip" <<'PY'
import os, sys, zipfile
name, out = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for root, dirs, files in os.walk(name):
        dirs[:] = sorted(d for d in dirs if not d.startswith("."))
        for f in sorted(files):
            if not f.startswith("."):
                z.write(os.path.join(root, f))
PY
  echo "$OUT/$name.zip"
done
echo "Upload each ZIP above, one skill at a time: claude.ai > Customize > Skills > + > Create skill > Upload a skill."
