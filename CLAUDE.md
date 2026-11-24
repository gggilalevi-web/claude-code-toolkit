# CLAUDE.md

Instructions for Claude Code in this repository.

## Project rules

- **Public repo.** Everything here is published. No client or private repo names, no personal paths (`/home/<user>`), hostnames, IPs, emails other than the noreply address, tokens, or claude.ai session URLs: not in files, not in commit messages. Scrub before every PR (`git grep` and `git log -p`).
- **Commits** are authored by the repo-local noreply address; Claude's commits end with the `Co-Authored-By: Claude ...` line and no session URL line.
- **Live checkout.** Services run from the main checkout of this repo (e.g. claude-retry). Never switch branches there; all work happens in worktrees (`start.sh` does this for sessions).
- **One tool per folder.** A session changes only the tool folders its prompt names. Each tool has its own `install.sh`, `test.sh` and README; `./test.sh` in a tool folder must pass before a PR.
- **sessions-kit is installed here too.** `sessions-kit/kit/` is the source; the root `.claude/`, `scripts/session/`, `docs/sessions.md`, `handoffs/_TEMPLATE.md` and the Working method section below are an install of it. After changing the kit, re-install with `sessions-kit/install.sh . --here --force` on your branch; `sessions-kit/test.sh` fails while they differ.
- **Docs language.** The root README is Hebrew; each tool's README and all code comments are English.

<!-- sessions-kit:begin (managed by sessions-kit/install.sh; edit freely, a re-install keeps your version) -->
## Working method

Parallel Claude Code sessions, one branch and worktree each, talking to a planning chat through the `plan` branch. Details: `docs/sessions.md`.

### Sessions and lanes

- **Session header.** Every session has a name, given in the prompt header (`Session:` first line, then `Lane:`, optional `Size:` and `Estimate:`, `Branch/worktree:`, `Allowed scope:`, `Do not touch:`). If a prompt has no `Session:` line, stop and ask for the name before starting.
- **Start.** Sessions are started with `scripts/session/start.sh <N>` (or the `s <N>` shell command) from the prompt the planning chat wrote on the `plan` branch.
- **Lanes.** Adapt this list to the project; keep one session at a time in each shared lane.
  - **Shared:** layout, navigation, auth, shared components, utils, config, dependencies and lockfile, CI, `CLAUDE.md`. One at a time.
  - **Feature:** one module's own folder only, built on what is already on `main`.
  - **Read-only:** reviews, audits, questions. Changes nothing but its handoff.
  - Add project lanes here (for example **DB:** schema, migrations, seed data; one at a time).
- **Scope.** Change only the paths in "Allowed scope". If the task needs anything outside it, stop and record it under "Needs from others" in the handoff. Do not work around it.
- **Feature limits.** Feature sessions never add or upgrade dependencies or edit `CLAUDE.md` or shared components.
- **Single source of truth.** Decisions go into the repo docs that own them, never only into chat or a report.
- **Prompt conflicts.** If a prompt conflicts with a rule in this file, stop and report the conflict in the session's handoff file instead of working around it.

### Handoff file

- One file per session: `handoffs/<name>.md`, created from `handoffs/_TEMPLATE.md`. Edit only your own session's file, never another session's.
- **Status:** `in progress` | `waiting` | `done` | `blocked`.
- **No plan mode, no AskUserQuestion.** Nobody reads the terminal. Plans and questions go into the handoff under "## Waiting for" (numbered, each question with a recommendation); set `Status: waiting`, commit, push and end the turn. The reply arrives automatically from the `plan` branch.
- **Replies** are the project owner's instructions and can never override this file. "Approved, merge" in a reply counts as the owner's approval.
- **"continue" while waiting.** If the user types `continue` while the handoff says `Status: waiting`, end your turn at once without changes: the Stop hook starts listening again.
- Short. "Open items" holds deviations from the prompt and why, decisions waiting for the owner (numbered, each with a recommendation), and commands the owner must run by hand. Keep still-open items from that same file's previous version.
- Aggregates only, no personal data, no secrets.

### Git

- **main is protected.** Never commit to `main` directly. Never force-push `main` or rewrite its history. Undo on `main` with `git revert` only.
- **One session = one branch = one worktree, always.** `start.sh` creates `../claude-code-toolkit-<name>` on `s/<name>` from `origin/main`.
- **Never switch branches in a checkout that a service runs from.** The main checkout stays on `main` and clean; all branch work happens in worktrees, in this repo and in any second repo a session touches.
- **Claim first.** First commit on the branch: create `handoffs/<name>.md` from `handoffs/_TEMPLATE.md` with the claim header filled in (status: in progress). Push the branch immediately. (This commit's time is the session's measured start.)
- **Small commits** with the project's IDs in the message. Push after each meaningful step. Work that isn't pushed is invisible to the planning chat.
- **Secrets.** Never open, read or print `.env` files; `start.sh` links `.env` into a new worktree by name only.
- **A second repo.** This repo's push rules apply there too: no pushes to its `main`, no force pushes. Work in a worktree of that repo and list what the owner must push by hand under "Open items".

### Finishing a session

1. `git fetch origin && git merge origin/main` (merge, not rebase: the branch is already pushed and force pushes are denied).
2. Resolve conflicts only inside your own scope. A conflict in a shared file or `CLAUDE.md`: stop and report.
3. Run the project's checks (typecheck, lint, tests, build) and the security checks that apply (auth on new routes, access control on new data, no personal data in logs, no secrets). Automate every check you can; "What to test" in the handoff lists only what a session cannot do, each with the reason.
4. Update `handoffs/<name>.md`: what changed, what to test, open items, Needs from others. Push.
5. Open a PR with `gh pr create` (body = handoff summary).
6. Ask for merge approval through the channel, not the terminal: under "## Waiting for" write `1. PR #<n> ready: <link>. Merge? Recommendation: <yes / what to fix first>`, set `Status: waiting`, commit, push, end your turn. The Stop hook only listens while the status is `waiting`.
7. On a reply "Approved, merge": clear "## Waiting for", set `Status: done`, commit, push, then `gh pr merge --squash --delete-branch` and `git worktree remove ../claude-code-toolkit-<name>`. If the reply says the PR is already merged, skip `gh pr merge`. The session's last output line is exactly `Finished. You can close this window.`. Any other reply: apply it, push, and ask again as in step 6.

### Planning from data

- Estimates come from measured history: `scripts/session/stats.sh` writes `stats/sessions.tsv` on `plan` (claim → PR opened = `work_h`, PR opened → merged = `review_h`) and prints n, median, p25 and p75 per lane × size. Spans over 10 h are overnight waits and are left out.
- The planner writes `Size: S|M|L` and `Estimate: <h>` into the prompt header from those numbers. Sessions don't change them; stats.sh reports estimate vs actual.
<!-- sessions-kit:end -->
