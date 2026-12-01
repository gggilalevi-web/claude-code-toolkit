# claude-retry

Types `try again` into Claude Code when it gets stuck on a passing API error, so a long
session doesn't sit idle until you notice.

## The problem

When Claude Code loses its connection mid-answer, or the API is overloaded, it stops
with something like

    ● API Error: Connection lost mid-response. The response above may be incomplete.

and waits until someone types something. If you run several sessions in tmux, or leave
one working while you're away, that can mean hours of nothing. Typing `try again` almost
always picks the work up where it stopped.

## Why not a Claude Code hook?

Claude Code fires a `StopFailure` hook when a turn ends on an API error, but its output
and exit code are ignored: a hook can log the failure, not make Claude continue. The
`Stop` hook, which *can* keep Claude going, isn't fired for API errors. So the retry has
to come from outside, the way you would do it yourself: by typing into the terminal.
That's why claude-retry works through tmux.

## What it does

Every 60 s it looks at every tmux pane of your user (all sessions and windows). For a
pane running Claude Code that is sitting idle right after a transient API error
(connection lost, overloaded, timeout, 5xx), it:

1. checks that the API is actually up (once per loop, shared by all panes):
   - `curl` to `https://api.anthropic.com/v1/messages` without a key: any answer below
     500 (401, 405, ...) means reachable; a timeout, a connection error or a 5xx/529
     means down;
   - Anthropic's status page (`https://status.claude.com/api/v2/summary.json`): a major
     or critical incident on the Claude API or Claude Code component means down.
     Incidents on other components (claude.ai, cloud platforms) are ignored, and if the
     status page itself can't be fetched, the curl probe decides.

   If it's down it types nothing, logs `API down, waiting` (once per outage) and doesn't
   count it as an attempt.
2. types `try again` + Enter, on a backoff per pane: 1, 3 and 10 minutes after the error
   was first seen. If a retry was held back because the API was down, the later ones keep
   their spacing. After the 3rd retry has failed it logs `leaving it to you` and leaves
   the pane alone until the error clears (a retry worked, or you dealt with it).

## It types nothing when

- the pane isn't Claude Code (`claude` / `node`), or the screen layout isn't recognised;
- the input box holds anything you typed (a dim placeholder is fine);
- Claude is already working again, or a newer message follows the error;
- the error is not a transient one (e.g. 401 authentication);
- the API is down (see above);
- the pane's retries are used up (see above).

## Requirements

- Linux with systemd user services (`systemctl --user`)
- tmux, python3 (3.9+), curl
- Claude Code running **inside tmux**

Not supported: Claude Code sessions outside tmux (plain terminal, IDE, desktop or web
app), Windows, macOS.

## Install

Normally installed by the toolkit's one install script: `add-project.sh` at the toolkit root
runs this installer the first time, and `add-project.sh --update-server` runs it again
(see the [root README](../README.md)). By hand:

    git clone https://github.com/gggilalevi-web/claude-code-toolkit.git
    cd claude-code-toolkit/claude-retry
    ./install.sh

`install.sh` checks the requirements, runs the self-test, turns on lingering for your user
(so the service keeps running after you log out; it tries without sudo first) and installs
a systemd user service that points at this folder. Clone it wherever you like; if you move
the clone, run `./install.sh` again. To update: `git pull && ./install.sh`.

## Check / stop

- What it did: `tail ~/.local/state/claude-retry/claude-retry.log`
- What it would do right now, for every pane, plus the health check, without typing:
  `./claude-retry.sh --check`
- Is it running: `systemctl --user status claude-retry`
- Pause it: `systemctl --user stop claude-retry` (start again with `start`)
- Remove it: `./uninstall.sh` (add `--purge` to delete the log too)

## Settings

| Variable | Default | Meaning |
|---|---|---|
| `CLAUDE_RETRY_INTERVAL` | `60` | seconds between looks at the panes |
| `CLAUDE_RETRY_BACKOFF` | `60,180,600` | when to retry, in seconds after the error was first seen; the number of values is the number of retries |
| `CLAUDE_RETRY_API_URL` | `https://api.anthropic.com/v1/messages` | endpoint probed by the health check |
| `CLAUDE_RETRY_STATUS_URL` | `https://status.claude.com/api/v2/summary.json` | status page checked by the health check |

Set them at install time (`CLAUDE_RETRY_BACKOFF=120,300,900 ./install.sh`), or later with
`systemctl --user edit claude-retry`:

    [Service]
    Environment=CLAUDE_RETRY_BACKOFF=120,300,900

then `systemctl --user restart claude-retry`.

## Tests

`./test.sh` needs no network and no tmux. It checks:

- the screen decision (`should_retry.py`) against the sample screens in `fixtures/`;
- the health check (`health.py`) with a fake `curl`: reachable, timeout, refused, 5xx/529,
  and status-page incidents (`fixtures/status/`);
- the backoff schedule (`lib.sh`) with a fake clock and fake typing.

## Adding a fixture

If Claude Code changes its screen and a real error isn't picked up (or something is
picked up that shouldn't be):

1. Run `./claude-retry.sh --check` and find the pane.
2. Save its screen: `tmux capture-pane -p -e -t <pane> -S -60 > fixtures/new-case.txt`
   (`<pane>` as printed by `--check`, e.g. `work:0.0`). Remove anything private from the
   file: it's plain text.
3. Add `expect new-case.txt yes` (or `no`) to `test.sh`.
4. Adjust `should_retry.py` until `./test.sh` passes. Keep the rule that an unknown
   layout means "type nothing".

## Files

| File | What |
|---|---|
| `claude-retry.sh` | the watcher loop and `--check` |
| `lib.sh` | per-pane backoff, health-check caching, logging |
| `should_retry.py` | reads one pane's screen, decides whether to type |
| `health.py` | API probe + status page |
| `install.sh` / `uninstall.sh` | the systemd user service |
| `test.sh`, `fixtures/` | self-test |
