# Session: release-prep
- Lane: Shared (repo-wide: root README, new root files, templates, history clean-up branch)
- Branch: s/release-prep
- Allowed scope: README.md, GETTING-STARTED.md (new), install.sh and test.sh at the root (new), project-docs/** (new), skills/ only for links; a local branch `history-clean` (never pushed by the session)
- IDs: release-prep
- Status: waiting
<!-- Status values: in progress | waiting | done | blocked. "waiting" = questions below, reply comes via the plan branch. -->

## Waiting for
1. PR #6 (release-fixes) ready: https://github.com/gggilalevi-web/claude-code-toolkit/pull/6. Merge? Recommendation: yes.
2. `git filter-repo` isn't installed on this server. Recommendation: let me use the built-in `git filter-branch` instead (`--env-filter` for the email, `--tree-filter` with `sed` for the two names, which is fine for a repo this small). It needs no install, gives the same result, and gets the same checks. Alternative: you run `sudo apt install git-filter-repo` first and I use `--replace-text`. Reply "filter-branch" or "installed".

## Log
- claimed
- steps 1-4 committed; all test.sh pass; scrub of tree, history and PR pages done
- PR #5 opened; asked for merge approval
- reply 001 received: PR #5 merged by the planning chat; both names to be replaced; release-fixes PR first
- release-fixes committed (skill rule 2, GETTING-STARTED line, final toolkit-autostart handoff); tests pass
- PR #6 opened; asked for merge approval and the filter tool

## What changed
**Follow-up PR (release-fixes, reply 001):**
- `skills/parallel-sessions/SKILL.md`: new rule 2 right after rule zero. With session-autostart watching the repo, the chat starts sessions itself: it writes `go/<today>/<N>` on `plan` (after the owner's approval where needed), pushes, and confirms within about 2 minutes that `s/<name>` was claimed. It gives `s N` only when the repo isn't watched or the start failed, and asks the owner once if it doesn't know. The rules after it are renumbered 3-16 (nothing refers to them by number). The intro, rule 1 and the queue rule now mention the marker. `skills/README.md` has one matching bullet.
- `GETTING-STARTED.md`: one line under session-autostart.
- `handoffs/toolkit-autostart.md`: replaced with its final `done` version from `s/toolkit-autostart`, byte for byte, as reply 001 allowed.
- From the session's own branch `s/release-prep` (CLAUDE.md: one session = one branch). The PR title carries `release-fixes`.

**PR #5 (merged):**
- `GETTING-STARTED.md` (Hebrew): requirements, clone, `s` command, sessions-kit into your repo, skill upload, optional add-ons (session-autostart, claude-retry, project-docs), the first day ("מה עושים היום?", `s N`, approval word, `Finished. You can close this window.`). Each step links to the tool README.
- `install.sh` (root): `--repo <path> [--retry] [--autostart] [--s-command] [--skill] [--all] [--dry-run]`. Calls the tools' own installers in order (sessions-kit into `--repo`, s command, skill ZIP, claude-retry, session-autostart with `--repo`), prints each command and the installer's output, stops at the first failure with its exit code, ends with a done/later summary. Edits no rc file. `--dry-run` prints the commands and runs none. Without `--repo` only the machine-level add-ons run. Deviation: `--autostart` needs the kit on the repo's checkout (session-autostart refuses otherwise), but the kit's installer only opens a PR. So right after that PR, the step is listed as `later` (merge, pull, run the same command again) instead of failing.
- `test.sh` (root, 35 checks): stub installers (calls, arguments, order, `--dry-run` calls none, stop on failure, argument errors, autostart before the kit), the real `--dry-run` names the real installers and changes nothing, the real `--s-command` under a scratch HOME leaves `.bashrc`/`.zshrc` byte-identical, every relative Markdown link resolves.
- `project-docs/`: templates `prd.md` (glossary "Hebrew term | Code name | Meaning"), `erd.md` (Mermaid erDiagram), `stack.md` (dated decisions, replaced by new rows), `milestones.md` (acceptance checks), `control.md` (status per milestone, open decisions, blocked, next). `install.sh <repo> [--dry-run]` copies them into `<repo>/docs/`, never overwrites (symlinks included), reports added/kept. `test.sh` (25 checks), README.
- Root README: GETTING-STARTED link at the top, sessions-kit first as the core, a project-docs row, the root installer, no coordinator row.

## What to test
- Done by the session: `./test.sh`, `project-docs/test.sh`, `claude-retry/test.sh`, `sessions-kit/test.sh`, `session-autostart/test.sh`, `skills/test.sh` all pass; the link check fails on a planted broken link.
- By hand (needs a real second repo and a GitHub PR, which a session shouldn't create): `./install.sh --repo <a test repo> --all` once for real.
- Read GETTING-STARTED.md for tone. Only you can judge that.

## Open items
1. **Commit metadata (known):** only 29aa8ab on main has the personal gmail address as author. Every other commit on every branch uses the noreply address (or GitHub's or Claude's noreply address). Fixed in `history-clean`, built after the release-fixes PR is merged. Exact commands follow then.
2. **Private names found** (git history has no personal paths, IPs, hostnames, tokens or session URLs):
   Both names get replaced in history (reply 001): `history-clean` (main) and `plan-clean` (plan), after the release-fixes PR is merged.
   - The private setup repo's name: main's tree in `handoffs/toolkit-autostart.md`, main's history in 8801c17 (PR #4 squash), branch `s/toolkit-autostart`, `plan` commits df9c66a and 816f508.
   - The app repo's name: `plan:prompts/2026-11-29/22.md` (commit df9c66a) only.
   - PR pages: cleaned by the planning chat (reply 001).
3. **Remote branches to delete after release** (GitHub UI > Branches): `s/skills-sessions-method`, `s/toolkit-autostart`, and `s/release-prep` if it's still there after the merge. The old remote branches `claude-retry` and `sessions-kit` are already gone.
4. Keep GitHub's "Keep my email addresses private" and "Block command line pushes that expose my email" on. Later squash merges already use the noreply address, so they seem to be on.

## Needs from others
