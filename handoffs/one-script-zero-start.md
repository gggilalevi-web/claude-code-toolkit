# Session: one-script-zero-start
- Lane: Shared (root install entry point, READMEs, GETTING-STARTED.md, root tests, the planning-chat skill)
- Branch: s/one-script-zero-start
- Allowed scope: add-project.sh, setup-server.sh, test.sh, README.md, GETTING-STARTED.md; skills/parallel-sessions/SKILL.md, skills/README.md, skills/test.sh; tool READMEs where they name the root scripts; a new internal file for shared server-setup logic if needed
- IDs: one-script-zero-start
- Status: waiting
<!-- Status values: in progress | waiting | done | blocked. "waiting" = questions below, reply comes via the plan branch. -->

## Waiting for
Plan. I go ahead with the recommendations unless the reply says otherwise.

1. **How "installed" is decided** (per shared part, each on its own):
   - session-autostart: `systemctl --user cat session-autostart.service` succeeds (the unit is known to systemd). This is the same check add-project.sh uses today.
   - claude-retry: `systemctl --user cat claude-retry.service` succeeds.
   - `s` command: `${XDG_DATA_HOME:-~/.local/share}/sessions-kit/s.sh` exists.
   - When all three are there: one line, `Shared parts: already on this server (session-autostart, claude-retry, s command)`, and only the project part runs. When some are missing: only those installers run (session-autostart: `--init-repos` first, as today), and the others are listed as already there.
   - Whether the rc file sources `s.sh` is not part of "installed". It is only checked for the summary, which prints the line to add. No rc file is edited.
   - A unit that is installed but stopped counts as installed. `--update-server` re-runs its installer, which restarts it. Recommendation: keep this. Checking `is-active` as well would reinstall a service that the owner stopped on purpose.
2. **Fate of setup-server.sh**: removed. Its logic moves into add-project.sh as functions (requirements, shared parts, the `s` line), with one implementation and no `lib/` file, because there is only one caller. Recommendation: remove it. A wrapper keeps a second name alive in the repo that people would keep finding. Earlier handoffs that mention it stay as they are (other sessions' files). Alternative if you prefer: a 5-line `setup-server.sh` that prints "use add-project.sh (--update-server to update)" and exits 1.
3. **Flag name**: `--update-server`. It takes no project argument (with one, it exits 2 with the usage line) and can be combined with `--dry-run`. It runs the requirements check, then every shared installer again (missing or not) and prints the summary. Recommendation: keep `--update-server`, because it says what it touches.
4. **Order of one run**: arguments (bad usage: exit 2) → requirements (missing: exit 1 with the full list, nothing installed or cloned, also with `--dry-run`) → the project argument is checked without changing anything (missing path, a folder that is not the same clone, a worktree: stop before installing anything) → shared parts → clone → sessions-kit PR → session-autostart list → summary. I check the argument before the shared parts so that a typo does not leave the server half set up. The prompt orders it "requirements, then shared parts, then project". This only moves the side-effect-free checks forward.
5. **Summary**: the same three groups, now including the shared parts. Next step: `merge the sessions-kit PR <link> (or tell the planning chat it is done; it merges on your approval word), then once: git -C <repo> pull`, then the `~/.bashrc` line if `s` is not sourced. On a fresh server it also gives the skill upload line. The planning-chat line stays.
6. **Root test.sh cases** (the setup-server.sh section goes; its checks move to add-project.sh):
   - fresh server: requirements, then shared installers in order (session-autostart, claude-retry, s), then clone, kit and list. Empty repos file created, `.bashrc` unchanged, the `.bashrc` line in the next step.
   - second project: no shared installer runs, the one "already on this server" line, the project part runs.
   - partial: only claude-retry missing → only its installer runs.
   - `--update-server`: every shared installer runs again, no clone and no kit. With a project argument: exit 2. With `s` already sourced: no line to add.
   - missing requirements (tmux gone, gh logged out, no systemd): exit 1, all three named, no installer and no clone, `nothing was installed`. With `--dry-run`: exit 1 too.
   - `--dry-run` on a fresh server: exit 0, nothing run, nothing written, every step printed (init-repos, both services, s, clone, kit, list).
   - Kept as they are: URL forms, existing clone, other folder, non-repo path, missing path, worktree, kit merged, already listed, bad arguments, installers exist, Markdown links. "setup-server not run" is replaced by the fresh-server case.
7. **Skill and docs**: as the prompt describes. Rule 3 becomes "Starting a project: assume nothing", with stages A/B. Rule 2 and the intro get the one-script wording. Numbering is unchanged (rule 3 is replaced in place). README and GETTING-STARTED get the same five steps as stage A, and `--update-server` once, under updating. The three tool READMEs name add-project.sh only.

## Log
- claimed; plan written

## What changed

## What to test

## Open items

## Needs from others
