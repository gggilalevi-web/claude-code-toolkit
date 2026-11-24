#!/usr/bin/env python3
"""Decide whether a Claude Code tmux pane is idle right after a transient API error.

Reads one pane capture (`tmux capture-pane -p -e`, ANSI kept) on stdin and exits 0 when
"try again" should be typed, 1 otherwise. Prints the reason on stderr for the log.
With `--working` it only answers "is Claude busy right now?" (exit 0 = busy).

It says yes only when ALL of these hold, so an unknown screen layout means "do nothing":
  - the bottom of the screen has Claude Code's input box (two horizontal rules with a
    "❯" prompt line between them);
  - the input box is empty or shows only the dim placeholder (nothing the user typed);
  - the last API error in the transcript above the box is a transient one
    (connection lost, overloaded, timeout, 5xx);
  - nothing happened after that error: no newer user message ("❯ ..."), no spinner,
    no "esc to interrupt".
"""

import re
import sys

ANSI = re.compile(r"\x1b\[[0-9;?]*[A-Za-z]")
RULE = re.compile(r"^\s*[─━]{20,}")  # a rule, possibly ending in a label (the session name)
PROMPT = re.compile(r"^\s*[│┃]?\s*[❯>]\s?")
TRANSIENT = re.compile(
    r"API Error.*("
    r"Connection lost|Connection error|connection reset|ECONNRESET|socket hang up|fetch failed|"
    r"[Oo]verloaded|timed out|[Tt]imeout|"
    r"\b5\d\d\b"
    r")"
)
API_ERROR = re.compile(r"API Error")
SPINNER = re.compile(r"\w…\s*\(\d|esc to interrupt", re.IGNORECASE)
DIM = ("\x1b[2m", "\x1b[90m", "\x1b[38;5;8m", "\x1b[38;5;24")  # dim / grey = placeholder text


def strip(s: str) -> str:
    return ANSI.sub("", s).rstrip()


def decide(raw_text: str) -> tuple[bool, str]:
    raw = raw_text.splitlines()[-60:]
    text = [strip(line) for line in raw]

    rules = [i for i, t in enumerate(text) if RULE.match(t)]
    if len(rules) < 2:
        return False, "no input box found"
    top, bottom = rules[-2], rules[-1]
    box = [i for i in range(top + 1, bottom) if text[i].strip()]
    prompt_lines = [i for i in box if PROMPT.match(text[i])]
    if not prompt_lines:
        return False, "no prompt line in the input box"
    for i in box:
        typed = PROMPT.sub("", text[i]).strip() if i in prompt_lines else text[i].strip()
        typed = typed.strip("│┃ ")
        if typed and not any(code in raw[i] for code in DIM):
            return False, "input box holds typed text"

    transcript = text[:top]
    errors = [i for i, t in enumerate(transcript) if API_ERROR.search(t)]
    if not errors:
        return False, "no API error on screen"
    last = errors[-1]
    if not TRANSIENT.search(transcript[last]):
        return False, "last API error is not a transient one"
    for t in transcript[last + 1 :]:
        if PROMPT.match(t) and PROMPT.sub("", t).strip():
            return False, "a newer message follows the error"
        if SPINNER.search(t):
            return False, "Claude is working again"
    if any(SPINNER.search(t) for t in text[bottom:]):
        return False, "Claude is working again"
    return True, "idle after a transient API error"


def is_working(raw_text: str) -> bool:
    """True when the screen shows Claude busy (spinner / "esc to interrupt").

    Used only by the watcher's backoff bookkeeping, to tell "a retry is still running"
    from "the retry finished"; it never makes the watcher type anything.
    """
    return any(SPINNER.search(strip(line)) for line in raw_text.splitlines()[-60:])


def main() -> int:
    raw = sys.stdin.read()
    if sys.argv[1:] == ["--working"]:
        busy = is_working(raw)
        print("working" if busy else "idle", file=sys.stderr)
        return 0 if busy else 1
    ok, reason = decide(raw)
    print(reason, file=sys.stderr)
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
