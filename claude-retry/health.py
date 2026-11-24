#!/usr/bin/env python3
"""Is the Claude API usable right now? Checked once per watcher loop, before typing.

Two checks, both with curl (so tests can put a fake curl first on PATH):
  1. Probe the API endpoint without credentials. Any HTTP answer below 500 (401, 405, ...)
     means it is reachable. A timeout, a connection error or a 5xx (incl. 529) = down.
  2. Anthropic's status page (statuspage.io summary JSON). An unresolved incident with
     impact "major" or "critical" that names the Claude API or Claude Code component, or
     one of those components in "major_outage" = down. Incidents on other components
     (claude.ai, cloud platforms, ...) are ignored. If the status page itself can't be
     fetched, that alone does not count as down: the probe in step 1 decides.

Prints one line ("up: ..." / "down: ...") on stdout. Exit 0 = up, 1 = down.
"""

import json
import os
import re
import subprocess
import sys

API_URL = os.environ.get("CLAUDE_RETRY_API_URL", "https://api.anthropic.com/v1/messages")
STATUS_URL = os.environ.get(
    "CLAUDE_RETRY_STATUS_URL", "https://status.claude.com/api/v2/summary.json"
)
WATCHED = re.compile(r"^(Claude API|Claude Code)\b")
BAD_IMPACT = {"major", "critical"}
DONE = {"resolved", "postmortem", "completed"}


def curl(args: list[str]) -> tuple[int, str]:
    try:
        p = subprocess.run(
            ["curl", "-s", "--max-time", "10", *args],
            capture_output=True, text=True, timeout=30, stdin=subprocess.DEVNULL,
        )
    except (OSError, subprocess.TimeoutExpired) as e:
        return -1, str(e)
    return p.returncode, p.stdout


def api_probe() -> tuple[bool, str]:
    rc, out = curl(["-o", "/dev/null", "-w", "%{http_code}", API_URL])
    code = out.strip()
    if rc == 28:
        return False, "API timed out"
    if rc != 0 or not code.isdigit() or code == "000":
        return False, f"API unreachable (curl exit {rc})"
    if code.startswith("5"):
        return False, f"API answered {code}"
    return True, f"API reachable (HTTP {code})"


def status_page() -> tuple[bool, str]:
    rc, out = curl([STATUS_URL])
    if rc != 0:
        return True, "status page unavailable, ignored"
    try:
        data = json.loads(out)
    except ValueError:
        return True, "status page unreadable, ignored"
    for inc in data.get("incidents") or []:
        if inc.get("status") in DONE or inc.get("impact") not in BAD_IMPACT:
            continue
        hit = [c.get("name", "") for c in inc.get("components") or [] if WATCHED.match(c.get("name", ""))]
        if hit:
            return False, f"status page: {inc['impact']} incident on {', '.join(hit)}: {inc.get('name', '')}"
    for c in data.get("components") or []:
        if WATCHED.match(c.get("name", "")) and c.get("status") == "major_outage":
            return False, f"status page: {c['name']} in major outage"
    return True, "status page: no major incident on the API or Claude Code"


def check() -> tuple[bool, str]:
    ok, why = api_probe()
    if not ok:
        return False, why
    ok2, why2 = status_page()
    return ok2, f"{why}; {why2}"


def main() -> int:
    ok, why = check()
    print(f"{'up' if ok else 'down'}: {why}")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
