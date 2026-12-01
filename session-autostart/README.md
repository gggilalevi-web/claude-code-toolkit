# session-autostart

Starts [sessions-kit](../sessions-kit/) sessions on your server once the planning chat has
released them, so nobody has to type `s N`. The planning chat still decides what may start
and when (lanes, dependencies). This tool only carries out a release it finds on a repo's
`plan` branch. It can watch several repos.

It is an optional add-on to sessions-kit: each watched repo needs the kit installed (its
`scripts/session/start.sh` with `--detached`).

## The contract
- **Release marker**: a file `go/<YYYY-MM-DD>/<N>` on the `plan` branch (its content is
  ignored), written only by the planning chat. `<N>` is the same token as in
  `prompts/<YYYY-MM-DD>/<N>.md` (e.g. `go/2026-11-24/2.1`). The date is the planner's day
  the session should start on: in the repo's `SESSIONS_TZ` (from
  `scripts/session/config.sh`), or the system time zone if it has none, the same day
  `start.sh` uses.
- Every 30 s, for each repo in the repos file, the tool fetches `plan` and starts `<N>`
  when **all** of these hold:
  - the marker's date is the repo's today (it only ever lists `go/<today>/`);
  - `<N>` matches start.sh's own regex (`^[A-Za-z0-9]+(\.[A-Za-z0-9]+)*$`);
  - `prompts/<today>/<N>.md` exists on `<remote>/plan`;
  - the tool has not tried this (repo, date, N) before (its state file);
  - no tmux session `s<N>` exists (dots become dashes: `2.1` → `s2-1`).
- Right before each start it fetches `plan` again and re-checks the date, the marker and the
  prompt (an earlier start in the same round can take minutes).
- It starts it with `scripts/session/start.sh <N> --date <today> --detached`, run in the
  repo's main checkout. One attempt per marker: a failed start is logged and recorded, and
  never retried. A tmux session that already exists counts as that attempt (logged as
  skipped). It never passes `--resume`, never starts another date's marker and never
  writes to any git branch (fetch only).
- **Cancel**: delete the marker from `plan` before it is picked up. After pickup, once the
  journal or `--check` says `started`: `tmux kill-session -t s<N>` (`2.1` → `s2-1`). While
  a start is still preparing the worktree (`npm install`, a few minutes) there is no
  `s<N>` yet to kill.
- `s N` by hand keeps working next to it once `s<N>` exists: the tool sees the tmux session
  and skips. Don't run `s N` for a released marker while its automatic start is still
  preparing the worktree (or the other way round); wait for `started`.

`<remote>` is the repo's `SESSIONS_REMOTE` (default `origin`). Both settings are read from
`config.sh` as plain text, never sourced; a value that isn't a plain name, or a time zone
that doesn't exist (which would silently mean UTC, and so the wrong day), makes the repo
unusable until it's fixed.

**An `s<N>` left from an earlier day burns today's marker `<N>`.** Session numbers restart
every day and finished sessions keep their tmux window (`remain-on-exit`), so yesterday's
`s2`, still open, makes today's `go/<today>/2` a single `skipped` line, for good. Close old
sessions (`tmux kill-session -t s<N>`) before the day's markers go out, or start the
skipped one with `s N`.

tmux session names (`s<N>`) are shared by every repo on the server, so two configured repos
can't both run their own session `2` on the same day: the second one is skipped.

## Safety
The only command it runs is `<repo>/scripts/session/start.sh` from a configured main
checkout, with a `<N>` that passed the regex and a date the tool computed itself. Marker
files are never read. A marker name is only compared against the regex; invalid names
(spaces, `$(...)`, `;`, `../x`, subdirectories, ...) are logged once and never reach a
command line. A configured path that is a session worktree (not the main checkout), or has
no `start.sh`, is refused. `test.sh` proves this with hostile names (see "Tests").

## Requirements
- Linux with systemd user services (`systemctl --user`), bash 4+, git, GNU coreutils,
  `flock` (util-linux).
- tmux and Claude Code, on the PATH of the shell you install from.
- Each watched repo: sessions-kit installed, its main checkout on this machine. If the repo
  has a `package.json`, npm too (start.sh runs `npm install` in new worktrees).

## Install / update
Normally installed by the toolkit's one install script: `add-project.sh <repo>` at the
toolkit root installs the service with an empty repos file the first time, then adds each
repo to it (see the [root README](../README.md)). By hand:

Run from a normal login shell (where `s`, `claude` and `tmux` work), with the main checkout
of each repo to watch:

    git clone https://github.com/gggilalevi-web/claude-code-toolkit.git
    cd claude-code-toolkit/session-autostart
    ./install.sh ~/projects/my-repo [~/projects/other-repo ...]
    ./session-autostart.sh --check

`install.sh` checks each repo and adds it to the repos file, runs the self-test, enables
lingering (so the service keeps running after you log out), writes the systemd user unit
`~/.config/systemd/user/session-autostart.service` pointing at this folder, and
(re)starts it. Clone it wherever you like; after moving the clone, run `./install.sh`
again. To update: `git pull && ./install.sh` (no arguments: the repos file stays as it is).

A user service does not read `~/.profile`, so `install.sh` writes your shell's `PATH`
(absolute directories) plus `/usr/local/bin:/usr/bin:/bin` into the unit. It refuses to
install if tmux, claude or git isn't found on it (or npm, for a repo with `package.json`).
Re-run `install.sh` after moving or upgrading a tool that lives in a versioned directory.
If no tmux server is running when the tool starts a session, the new tmux server gets this
PATH too. If one is running, sessions get that server's environment, as with `s N`.
`./install.sh --print-unit` shows the unit without installing anything.

## Repos
The repos file `~/.config/session-autostart/repos` lists the main checkouts to watch, one
absolute path per line (a leading `~` is expanded; blank lines and `#` lines are ignored).
`install.sh` creates it. The service reads it again every round, so changes need no
restart; the journal logs the new list (`repos: ...`).

- **Add a repo**: `./install.sh ~/projects/other-repo` or
  `./session-autostart.sh --add-repo ~/projects/other-repo`. Both check it first (a main
  checkout, not a session worktree, with `scripts/session/start.sh` and a readable
  `config.sh`) and add it only once. Or add the line by hand; `--check` then shows whether
  it is usable.
- **Add a repo before the kit is merged**: `./session-autostart.sh --add-repo <repo> --pending`
  (what `add-project.sh` does while the kit's PR is open) skips only the `start.sh` check.
  The journal logs the repo as unusable once, and as recovered once the PR is merged and
  the checkout pulled.
- **Start with no repos**: `./session-autostart.sh --init-repos` creates the file with
  comments only (what `add-project.sh` does before installing the service); the service is
  idle until a repo is added.
- **Remove a repo**: delete its line.

State is kept per repo folder name, so two repos with the same folder name can't both be
watched: `--add-repo` refuses the second, and the service ignores it (logged).

## Check it
- What it did: `journalctl --user -u session-autostart -n 50`. One line per event, nothing
  when idle:
  - `watching the repos in <file> every 30s`, then `repos: <list>` (again whenever the
    file changes): the service started;
  - `released <repo> <date> <N>`, then `started ...: <start.sh's last line>`,
    `failed ...: <reason> (exit <code>, output in <file>)` or `skipped ...: tmux s<N> exists`;
  - `failed <repo> <date> <N>: interrupted ...`: the service stopped or the server rebooted
    during that start (check `tmux ls`); not tried again;
  - `ignored <repo> <date> <N>: no prompt ...` and `ignored <repo> <date>: invalid marker
    name ...`: once each;
  - `failed <repo>: fetch of plan ...`, `failed <repo>: cannot write state ...` or
    `failed <repo>: repo ... is unusable: <problem>`: once per failure streak, then
    `recovered <repo> ...`;
  - `ignored repo ...: another configured repo has the same name`;
  - `idle: no repos ...`: the repos file is missing or lists nothing;
  - `busy: ...`: a round waited 30 min for the lock (a `--once` run was stuck).
- Right now: `./session-autostart.sh --check` prints the repos file, each repo with its
  today and whether `<remote>/plan` is there, today's markers with their state, and
  whether tmux / claude / git / node / npm are found on the service's PATH. It starts
  nothing.
- One round in the foreground: `./session-autostart.sh --once`.
- Is it running: `systemctl --user status session-autostart`.

## State
`~/.local/state/session-autostart/<repo-folder-name>/<date>/`:
- `<N>`: `started <time> <last output line>`, `failed <time> <last output line>`,
  `skipped <time> tmux s<N> exists`, or `starting <time>` (written before the attempt, so a
  crash mid-start never leads to a second attempt; the next round reports it as
  `failed ... interrupted`). If the state can't be written, nothing is started;
- `<N>-output.log`: the full stdout + stderr of that start.sh run;
- `<N>-noprompt`, `invalid-<hash>`: "logged once" notes.

Dates older than 7 days are pruned. To let the tool try a marker again, delete its `<N>`
file (or just run `s N`).

## Stop / uninstall
- Stop for now: `systemctl --user stop session-autostart` (or `disable --now` to keep it off).
- Remove: `./uninstall.sh`. The repos file and the state are kept (`--purge` deletes them).

Stopping or removing the service never touches sessions it started (`KillMode=process`:
their tmux server may have been started from the service).

## Settings
Read by `install.sh` and written into the unit (re-run `install.sh` with them set to
change them):

| Variable | Default | Meaning |
| :- | :- | :- |
| `SESSION_AUTOSTART_INTERVAL` | `30` | Seconds between rounds |
| `SESSION_AUTOSTART_START_TIMEOUT` | `1200` | Seconds one start.sh run may take before it is cut off (recorded as failed) |
| `SESSION_AUTOSTART_REPOS_FILE` | `~/.config/session-autostart/repos` | Another repos file (absolute path) |
| `SESSION_AUTOSTART_PATH` | this shell's PATH | PATH for the service (and a tmux server it starts) |

Per repo, from its `scripts/session/config.sh` (written by sessions-kit): `SESSIONS_TZ`
(the day) and `SESSIONS_REMOTE` (where `plan` is fetched from).

The older `SESSION_AUTOSTART_REPOS` (space-separated repos in the unit) is no longer read:
`install.sh` refuses it and prints the `./install.sh <repos>` command to use instead.

## Tests
`./test.sh`, no network, no real tmux or claude: fake repos with a local bare origin and a
`plan` branch, a stub `start.sh` that records its arguments, and a stub `tmux`. It covers:
the repos file (missing → idle; `--add-repo` adds absolute paths once, refuses a repo
without start.sh and a second one with the same folder name; `--init-repos`; `--add-repo
--pending` adds a repo without start.sh but still refuses a worktree or a non-repo; comments, blank lines,
spaces, `~`); today's marker starts once and only once; other dates ignored; no prompt →
ignored and logged once, starts when the prompt arrives; existing tmux session → skipped
for good; failing start → recorded, not retried; marker removed before pickup → nothing;
hostile names (`a b`, `$(touch PWNED-1)`, backticks, `;`, `-rf`, a newline, `*`, `2.`, a
subdirectory, and a crafted `../x` tree entry) → logged as invalid, start.sh never called,
no tmux call with them, no `PWNED*` file created; several repos (each starts its own
marker from its own checkout; the same `N` in a second repo is skipped because `s<N>` is
taken; a repo added to the file while the service runs is picked up); per-repo
`SESSIONS_TZ` (two repos whose days always differ) and `SESSIONS_REMOTE`; a `config.sh`
value like `$(...)` or an unknown zone → repo refused, nothing run; pruning; the real loop
(one start over several rounds, a broken fetch logged once and its recovery); a marker
removed while an earlier start of the same round runs; a hanging start cut off by the
timeout; an interrupted start (`starting` left behind); unwritable state (skipped as root, who can write a read-only folder); a session
worktree as repo refused; `--check` (writes nothing, reads the installed unit's settings);
`install.sh --print-unit` (ExecStart is this folder with `%` and `$` escaped, quotes and
bad intervals refused, the old `SESSION_AUTOSTART_REPOS` refused).
Not covered: the day ending in the middle of a round (the code re-checks the date right
before each start); `install.sh` itself (it installs a real service).

## Files

| File | What |
|---|---|
| `session-autostart.sh` | the watcher loop, `--once`, `--check`, `--add-repo [--pending]`, `--init-repos` |
| `install.sh` / `uninstall.sh` | the systemd user service and the repos file |
| `test.sh` | self-test |
