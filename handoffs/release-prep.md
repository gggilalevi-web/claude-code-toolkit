# Session: release-prep
- Lane: Shared (repo-wide: root README, new root files, templates, history clean-up branch)
- Branch: s/release-prep
- Allowed scope: README.md, GETTING-STARTED.md (new), install.sh and test.sh at the root (new), project-docs/** (new), skills/ only for links; a local branch `history-clean` (never pushed by the session)
- IDs: release-prep
- Status: in progress
<!-- Status values: in progress | waiting | done | blocked. "waiting" = questions below, reply comes via the plan branch. -->

## Waiting for
1. PR #5 ready: https://github.com/gggilalevi-web/claude-code-toolkit/pull/5 (steps 1-4 and the scrub report below). Merge? Recommendation: yes.
2. The scrub found private names beyond the known email (Open items 2). `history-clean` as specified rewrites only the email, so the private setup repo's name stays in main's history and the app repo's name stays on `plan`. Should I also replace those two names in history? Recommendation: yes, both, with `git filter-repo --replace-text` limited to exactly those two names (→ `setup-repo`, `app-repo`). The replacement list lives in a file outside the repo, so the names never land in a commit. Do it on main inside `history-clean` (then `git diff origin/main history-clean` shows only those names, in `handoffs/toolkit-autostart.md`), and on `plan` as a second local branch `plan-clean`. You push both with the same lease commands. Reply "email only" to keep the prompt's scope.

## Log
- claimed
- steps 1-4 committed; all test.sh pass; scrub of tree, history and PR pages done
- PR #5 opened; asked for merge approval
- reply 001 received: PR #5 merged by the planning chat; both names to be replaced; release-fixes PR first

## What changed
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
1. **Commit metadata (known):** only 29aa8ab on main has the personal gmail address as author. Every other commit on every branch uses the noreply address (or GitHub's or Claude's noreply address). The fix (`history-clean`) comes after PR #5 is merged, as the prompt says. Exact commands follow then.
2. **Private names found** (git history has no personal paths, IPs, hostnames, tokens or session URLs):
   - The private setup repo's name: main's tree in `handoffs/toolkit-autostart.md` (another session's file, so I didn't edit it), main's history in 8801c17 (PR #4 squash), branch `s/toolkit-autostart`, `plan` commits df9c66a and 816f508.
   - The app repo's name: `plan:prompts/2026-11-29/22.md` (commit df9c66a) only.
   - **PR pages** (they become public with the repo; edit them in the GitHub UI, git can't): PR #1's body ("Scrub" section) lists the private words searched for, the gmail address and the setup repo's name. PR #4's body names the setup repo and its path. Recommendation: in both, cut those lines down to "scrubbed per CLAUDE.md".
   - Also visible after release: `handoffs/toolkit-autostart.md` on main is the stale `waiting` version, while the `done` version is only on its branch. It's harmless, but the planning chat may want it refreshed or removed before the talk.
3. **Remote branches to delete after release** (GitHub UI > Branches): `s/skills-sessions-method`, `s/toolkit-autostart`, and `s/release-prep` if it's still there after the merge. The old remote branches `claude-retry` and `sessions-kit` are already gone.
4. Keep GitHub's "Keep my email addresses private" and "Block command line pushes that expose my email" on. Later squash merges already use the noreply address, so they seem to be on.

## Needs from others
- `handoffs/toolkit-autostart.md` on main (owned by session toolkit-autostart): drop or genericize the setup repo's name if you choose "email only" in Waiting for 2.
