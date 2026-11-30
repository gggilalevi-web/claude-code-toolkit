# Session: two-step-install
- Lane: Shared (root install entry points, READMEs, GETTING-STARTED.md, root tests)
- Branch: s/two-step-install
- Allowed scope: setup-server.sh, add-project.sh (new), root install.sh, root test.sh, README.md, GETTING-STARTED.md; small non-interactive tool entry points the two scripts need, with tests; tool READMEs only for "normally installed via the root scripts"
- IDs: two-step-install
- Status: waiting
<!-- Status values: in progress | waiting | done | blocked. "waiting" = questions below, reply comes via the plan branch. -->

## Waiting for
1. PR #7 ready again after reply 001: https://github.com/gggilalevi-web/claude-code-toolkit/pull/7. Merge? Recommendation: yes.

## Log
- claimed
- scripts, tests, docs done; all checks pass
- PR #7 opened, waiting for merge approval
- reply 001 received
- reply 001 applied: complete stub PATH with a not-found report in root test.sh, root skip in session-autostart/test.sh

## What changed
- `setup-server.sh` (new, once per server): checks the requirements first (systemd user services, git, gh logged in, tmux, python3, curl, jq, claude) and stops with the list of what is missing. Then runs `session-autostart.sh --init-repos`, `session-autostart/install.sh`, `claude-retry/install.sh`, `sessions-kit/install-s-command.sh`. A second run re-runs each installer (update). Never edits rc files: checks whether `~/.bashrc`/`~/.zshrc` source `s.sh` and prints the line if not. `--dry-run` prints every step.
- `add-project.sh <path | URL | owner/repo>` (new, per project): stops first if the session-autostart unit is not installed ("run setup-server.sh first"). URL (https, `git@`, `ssh://`) or owner/repo: `gh repo clone` into `./<repo>`; an existing folder that is a clone of the same repo (origin compared as host/owner/repo, case-insensitive, `.git` ignored) is used, anything else stops. A repo path is used (a subfolder → its top; a worktree → refused, points at the main checkout). A non-repo path or a missing path stops with the clone command. Then `sessions-kit/install.sh <repo>` (PR in the repo; its URL is picked up, or the open PR is looked up with gh on a re-run) and `session-autostart.sh --add-repo <repo>` (`--pending` while start.sh is not on the checkout). `--dry-run` prints every step.
- Both end with a summary: Installed now / Already there / Next step.
- Root `install.sh` **removed** (item 4: chose remove, as recommended). README, GETTING-STARTED and root test.sh updated; no other tracked file referred to it, apart from the earlier sessions' handoffs, which this session doesn't edit.
- `session-autostart.sh`: new `--init-repos` (empty repos file, so setup-server can install the service before any project) and `--add-repo DIR --pending` (skips only the start.sh check: right after add-project the kit's PR isn't merged yet). Tests added in `session-autostart/test.sh`; README updated. `install.sh` of session-autostart unchanged.
- Root `test.sh` rewritten: both scripts in a scratch HOME, with a PATH of stubs (gh, systemctl, tmux, python3, curl, jq, claude) and stub installers; the real `session-autostart.sh` and `install-s-command.sh`. Covers setup-server first run / second run / s already sourced / missing requirements / --dry-run, and add-project with https URL, git@ URL, owner/repo, existing same clone, existing other folder, clone of another repo, non-repo path, missing path, worktree, kit merged, already listed, setup-server not run, --dry-run, bad arguments. Markdown link check kept.
- Reply 001 fixes:
  - Root `test.sh`: the stub PATH used to be a hand-picked list, built with `command -v t && ln -s`, which silently skipped any tool it couldn't find, and any tool not on the list was missing too. It now links every command on the machine's PATH except the stubbed names (gh, systemctl, tmux, python3, curl, jq, claude), so the scripts and everything they call find the same tools as outside the test. It reports up front if bash, env, git, sed, grep, mkdir, mktemp, tee, readlink, dirname or basename is missing from the machine. Every run that exits 127, has `(exit 127)` in its output, or prints a `command not found` / `No such file or directory` / `not found` line fails with the names of the missing commands and the full output.
  - `session-autostart/test.sh`: the "unwritable state" case prints `skipped: running as root (...)` when `id -u` is 0.
  - Could not reproduce the 127 here: an strace of the add-project cases showed every command they exec resolving under the old stub PATH. Proof runs on this server: `env -i PATH=/usr/bin:/bin HOME=<scratch> ./test.sh` passes. A copy of the test with `tee` removed from the stub PATH fails with "a command was not found ...: tee" plus the output. `session-autostart/test.sh` with a fake `id` that prints 0 prints the skip line and passes.
- README.md (Hebrew): only the two scripts, one copy-paste block each, plus the tool table as "מה בפנים". GETTING-STARTED.md: steps are now server, project, skill upload, optional project-docs, first day.
- claude-retry, session-autostart, sessions-kit READMEs: one "Normally installed via the root scripts" paragraph each.

## What to test
- Run `./setup-server.sh` for real on the server, twice (the test uses stub installers; a real run restarts both services). Session couldn't: it would restart the live services.
- `./add-project.sh <a test repo>` for real, once with owner/repo from an empty folder, then merge the PR and `git pull`: check `session-autostart.sh --check` shows the repo usable. The session couldn't: it would open a real PR in another repo.
- If the clean root environment still fails, the root test now names the missing command. Send that line back.
- Checks run: root `./test.sh` and every tool's `test.sh` (claude-retry, project-docs, session-autostart, sessions-kit, skills) pass. Real `./setup-server.sh --dry-run` and `./add-project.sh <this repo> --dry-run` on this server print the expected steps. shellcheck isn't installed here, so it wasn't run.

## Open items
1. Approved in reply 001. Deviation: setup-server also requires `jq` (not in the prompt's list). The sessions-kit hooks need it, and the README already listed it. Recommendation: keep it.
2. Approved in reply 001. Deviation: add-project lists a repo on session-autostart before its kit PR is merged (`--pending`). Until the PR is merged and pulled, the journal logs the repo as unusable once, then as recovered. The alternative was to tell the owner to run add-project again after the merge. Recommendation: keep it, one run is enough.
3. Earlier handoffs (release-prep, toolkit-autostart) still mention `./install.sh --repo ...`. They are other sessions' files, so they are left as they were.

## Needs from others
