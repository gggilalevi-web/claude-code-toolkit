# Session: one-script-zero-start
- Lane: Shared (root install entry point, READMEs, GETTING-STARTED.md, root tests, the planning-chat skill)
- Branch: s/one-script-zero-start
- Allowed scope: add-project.sh, setup-server.sh, test.sh, README.md, GETTING-STARTED.md; skills/parallel-sessions/SKILL.md, skills/README.md, skills/test.sh; tool READMEs where they name the root scripts; a new internal file for shared server-setup logic if needed
- IDs: one-script-zero-start
- Status: waiting
<!-- Status values: in progress | waiting | done | blocked. "waiting" = questions below, reply comes via the plan branch. -->

## Waiting for
1. PR #9 ready again after reply 002: https://github.com/gggilalevi-web/claude-code-toolkit/pull/9. Merge? Recommendation: yes. After the merge, re-upload the skill ZIP to claude.ai.

## Log
- claimed; plan written
- reply 001 received (plan approved; plus the one-line start, four-step checklist, identity check)
- script, tests, skill, docs done; all checks pass; fable-reviewer pass; its 10 findings fixed
- PR #9 opened, waiting for merge approval
- reply 002 received
- reply 002 applied (rule 11); checks pass

## What changed
- `add-project.sh` is the only install script. Order: arguments (exit 2) → requirements (missing: the full list, exit 1, nothing installed or cloned, also with `--dry-run` and `--update-server`) → the project argument checked without changes (missing path, other folder, worktree stop here) → shared parts → clone → sessions-kit PR → session-autostart list → summary.
- Shared parts, each decided on its own: session-autostart and claude-retry = `systemctl --user cat <unit>` succeeds (a stopped unit counts); `s` = `~/.local/share/sessions-kit/s.sh` exists. Only the missing ones are installed (session-autostart with `--init-repos` first). All there: one line `Shared parts: already on this server (session-autostart, claude-retry, s command)`.
- `--update-server` (no project; with one: exit 2) re-runs every shared installer. rc files are never edited; the summary gives the `~/.bashrc` line when `s.sh` is not sourced.
- Summary: Installed now / Already there / Next step. Next step: `merge the sessions-kit PR <link> (or tell the planning chat it is done: it merges on your approval word), then once: git -C <repo> pull`, then the `.bashrc` line if needed, the skill upload line when a shared part was installed now, and the planning chat line.
- `setup-server.sh` removed (no wrapper). Its logic lives only in add-project.sh.
- The one-line start, the same in README.md, GETTING-STARTED.md and the skill: `mkdir -p ~/projects && cd ~/projects && { [ -d claude-code-toolkit ] || git clone https://github.com/gggilalevi-web/claude-code-toolkit.git; } && ~/projects/claude-code-toolkit/add-project.sh <owner>/<repo>`. It differs from the reply's draft line: it creates `~/projects` and `cd`s into it (the reply asked for both), and the clone is grouped in `{ ...; }` so a failed clone stops the line.
- Root `test.sh`: the setup-server section is replaced by add-project cases: fresh server `--dry-run` (7 steps printed, nothing run or written), missing requirements (exit 1, nothing cloned or written; with `--dry-run` and `--update-server` too), fresh server (shared installers, then clone and kit; `.bashrc` unchanged; next step order), second project (one line, no shared installer), one shared part missing (only its installer), `--update-server` (+ `--dry-run`, + with a project = exit 2, + `s` already sourced). New: the one-line start is extracted from the three files and must be identical; then it is run in the scratch HOME with a `git` shim that "clones" the fake toolkit: it creates `~/projects`, clones the toolkit once, and the second run does not clone it again. The "setup-server not run" case is gone (its behaviour no longer exists); the three URL-form clone cases moved into the fresh/second/partial cases; every other case is unchanged.
- Skill rule 3 replaced: "Starting a project: assume nothing, find the stage by checking" (stage A four-step checklist with the one line, verify and merge the kit PR, then `git pull` once; stage B project documents; hosting facts as stated; updating with `--update-server`; Why). The intro names add-project.sh. Numbering unchanged.
- Reply 002: skill rule 11 (Watching) gets two points: keep two check-ins scheduled ahead while any session runs or waits, and a first check-in about 3 minutes after releasing a plan-first session. The reasons are in the rule's Why. Its line in skills/README.md is updated too.
- README.md, GETTING-STARTED.md (Hebrew): one script; the four steps with the one line; `--update-server` once each, under updating. GETTING-STARTED: the skill comes first (built on the computer that opens claude.ai), project docs are written by the chat in stage B.
- After the fable-reviewer pass: owner/repo or a URL is checked read-only with `gh repo view` in the argument phase, so a typo or a repo without access stops before the shared parts (tested). `--update-server` that installs a missing part also gives "add a project" and the skill step. The skill step says to build the ZIP on the computer that opens claude.ai. The `--dry-run` merge step only shows when the kit is not on the checkout. The summary arrays are guarded for bash < 4.4. Docs: the one line needs only `git`, and `--dry-run` at its end still creates the folder and clones the toolkit. New tests: `--help` range, `--dry-run` with all shared parts there, `--dry-run` on a checkout with the kit, the one line with `--dry-run`.
- claude-retry, session-autostart, sessions-kit READMEs and skills/README.md name add-project.sh only.

## What to test
- Re-upload the skill ZIP to claude.ai after merge (`skills/install.sh ~/Downloads`, then replace the old skill). The session can't upload.
- A real run on a server: not done here (rules: no real install on this server, and it would open a PR in another repo). The tests run the script with stub installers, a stub gh and systemctl, and the real session-autostart.sh and install-s-command.sh in a scratch HOME. On a test repo: run the one line, check the summary, let the planning chat merge the PR, `git pull`, `session-autostart.sh --check`.
- Checks run: root `./test.sh`, `skills/test.sh`, `claude-retry/test.sh`, `session-autostart/test.sh`, `sessions-kit/test.sh` all pass. `./add-project.sh --update-server --dry-run` on this server prints the four shared steps and runs none. shellcheck isn't installed here.

## Open items
1. Deviations from the prompt: the checklist has four steps, not five (reply 001: clone and install are one line). A failed step now exits 1, as add-project.sh always did. setup-server.sh exited with the installer's own code.
2. On this server, `--update-server --dry-run` reports that `~/.bashrc` does not source `s.sh` (it prints the line to add). If `s` works in your shell, it is sourced from elsewhere and you can ignore the line. The check is the same one setup-server.sh made.
3. Earlier handoffs (two-step-install and others) still mention setup-server.sh. They are other sessions' files, so they are left as they were.

## Needs from others
- none
