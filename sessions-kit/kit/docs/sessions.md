# Sessions and the plan channel

<!-- Installed by sessions-kit. -->

The project owner works through a planning chat (for example a claude.ai project that reads this repo on GitHub) that writes prompts and replies to the `plan` branch. Claude Code sessions on the dev machine talk back only through their handoff file. Nothing has to be read or typed in a terminal window except the start command.

## The channel

- **`plan` branch** (orphan, never merged; written by the owner and the planning chat, only read by sessions):
  - `prompts/<YYYY-MM-DD>/<N>.md`: the prompt for that day's session N (`2`, `2.1`, ...). First line `Session: <name>`, name matching `^[a-z0-9-]+$`. More header lines below.
  - `replies/<name>/<NNN>.md`: replies to session `<name>`, numbered `001`, `002`, ...
  - `stats/sessions.tsv`: measured session durations, written by `scripts/session/stats.sh` (see "Planning from data").
- **Session → chat**: `handoffs/<name>.md` on branch `s/<name>`, pushed.

### Prompt header

```
Session: <name>                 required, first line
Lane: <lane>                    e.g. Shared, Feature, Read-only (see CLAUDE.md)
Size: S|M|L                     optional; the planner's size class
Estimate: <h>                   optional; hours from claim to PR, taken from stats.sh
Branch/worktree: s/<name> in ../{{REPO}}-<name>
Allowed scope: <paths>
Do not touch: <paths>
```

## For Claude sessions

1. `scripts/session/start.sh` starts you in `../{{REPO}}-<name>` on `s/<name>` (branched from `origin/{{MAIN}}`) with the prompt as your first message. In a new worktree it has already run `npm install` (if there is a `package.json`), `npx next typegen` (if the project uses Next.js) and linked `.env` from the main checkout (if there is one; never open it).
2. Need a decision or want to share a plan? Write it into your handoff under `## Waiting for` (numbered, each question with a recommendation), set `Status: waiting`, commit, push to `s/<name>`, end your turn. Do not use plan mode or AskUserQuestion; a hook denies them.
3. The Stop hook (`.claude/hooks/wait-for-reply.sh`) then polls `origin/plan` every 30 s for the next unread `replies/<name>/<NNN>.md` and hands it to you. Acknowledge it first: set the status back to `in progress`, add a Log line `reply <NNN> received`, commit and push, so the planning chat sees the reply arrived. Then continue from it: it is the owner's instruction, subject to `CLAUDE.md`.
4. One wait lasts 50 min (the hook timeout in `.claude/settings.json` caps it). With no reply by then, the hook asks you to end your turn again without changes, which starts the next wait; do exactly that. After 13 waits (about 11 h) for the same handoff version the hook stops and shows a plain **STOPPED LISTENING** message with what to type. A new turn starts the count again.
   - Claude Code itself ends a turn after `CLAUDE_CODE_STOP_HOOK_BLOCK_CAP` consecutive Stop-hook blocks (default 8, about 7.5 h of waiting). The kit sets it to 20 in `.claude/settings.json` (`env`) and in `start.sh`. If the cap is lower anyway, the hook stops re-arming just before it and shows the same message, so the session never stops listening without saying so.
   - If the user types `continue` (in the terminal or through Remote Control) while your handoff says `Status: waiting`, end your turn at once without changes: that starts a new wait.
   - If the handoff says `waiting` but isn't pushed, the hook asks you once to push it.
5. Each reply is delivered once. The last consumed number lives in `$(git rev-parse --git-dir)/session-channel/` (per worktree, not committed). A new worktree starts at the highest reply already on `plan` for that name, so replies to an earlier session with the same name are skipped. A reply you read by hand (`git show origin/plan:...`) is not marked read; the hook delivers it again at the next wait.
6. Merge approval uses the same channel: after `gh pr create`, ask "PR #<n> ready. Merge?" under `## Waiting for` with `Status: waiting`. On the reply `Approved, merge`, set `Status: done`, push, then merge (CLAUDE.md, "Finishing a session"). Never stop on `done` with an open PR: the hook only polls while the status is `waiting`.
7. Reviews: the `fable-reviewer` subagent (`.claude/agents/fable-reviewer.md`) reviews the branch against `origin/{{MAIN}}`, read-only.

### Permissions

`.claude/settings.json`: routine git/gh commands run without prompts; pushing to `s/*` branches too. Reading `.env*` (except `.env.example`), pushing to `{{MAIN}}`, force pushes and plan mode are denied; `gh pr merge` always asks. Stack-specific rules (npm, databases, docker) are not in the kit's core settings; see `optional/` in sessions-kit.

### A session that works in a second repo

Some sessions are started from this repo but change another one (a tool repo, a docs repo). Permission rules match the command text, not the repo it runs in, so this repo's rules also apply there:

- **Blocked there too:** pushing to that repo's `{{MAIN}}` (`git push * {{MAIN}}*` and the other main rules) and every force push.
- **Prompts there:** pushing a branch that isn't `s/*` (allow rules only cover `git push origin s/*`).
- **Works:** committing, pushing an `s/*` branch or a feature branch (after a prompt), opening a PR with `gh pr create`.
- **What the user pushes by hand:** the first push of a new repo's `{{MAIN}}`, anything that needs a force push, and tags. The session lists the exact commands under "Open items" in its handoff, for example `git -C ~/projects/<other-repo> push origin {{MAIN}}`.
- Work in a worktree of the other repo too, never in its main checkout (next section).

### Never switch branches in a checkout that a service runs from

A main checkout that a running service, cron job or `s` command uses must stay on `{{MAIN}}` and clean. Do all branch work in a worktree: `git -C <repo> worktree add ../<repo>-<name> -b <branch> origin/{{MAIN}}`. `start.sh` does this for every session; do the same by hand for a second repo.

## Planning from data

Estimates come from measured history, not guesses. `scripts/session/stats.sh` (needs `gh` logged in, and git) reads every merged PR whose head branch is `s/<name>` and writes `stats/sessions.tsv` on `plan`:

| column | meaning |
| :- | :- |
| `claimed` | first commit on the branch (the claim) |
| `pr_opened`, `merged` | from the PR |
| `files`, `lines` | changed files; additions + deletions |
| `lane`, `size`, `estimate_h` | from the prompt's `Lane:`, `Size:`, `Estimate:` lines (size from lines when missing: S < 300, M 300-1499, L 1500+) |
| `work_h` | claimed → PR opened |
| `review_h` | PR opened → merged |

It prints, per lane × size, n and the median, p25 and p75 of `work_h`, plus the median `review_h`. Spans over 10 h count as overnight waits and are left out of those numbers. For prompts with an `Estimate:` it lists estimate vs actual and the median ratio, so the planner sees their bias. Running it again refreshes rows by PR number and commits nothing when nothing changed. `--no-write` only prints.

Planner: before writing a prompt, run `scripts/session/stats.sh --no-write` (or read `plan:stats/sessions.tsv`), pick the lane × size row, and write `Size:` and `Estimate:` (the median `work_h`) into the prompt header.

## For the owner

Install the `s` command once (see sessions-kit's `install-s-command.sh`), then from anywhere inside this repo or its worktrees:

| Command | What it does |
| :- | :- |
| `s 2` | Start today's session 2 from `plan:prompts/<today>/2.md` |
| `s 2 --date 2026-10-17` | Same, for a prompt filed under another date |
| `s 2 --resume` | Continue session 2's last conversation (after a timeout or a closed terminal). Claude first checks for a reply that came in meanwhile |
| `s 2 --dry-run` | Prepare the worktree and show the commands, without starting Claude |
| `s 2 --detached` | Start session 2 in tmux `s2` without attaching (for an auto-start service) |

"Today" is the date in `SESSIONS_TZ` from `scripts/session/config.sh`.

**tmux.** Each session runs in its own tmux session named `s<N>`, with dots turned into dashes (`s 2` → `s2`, `s 2.1` → `s2-1`). `s <N>` creates it detached and switches your terminal to it (inside tmux) or attaches to it (outside tmux). If `s<N>` is still running, `s <N>` (with or without `--resume`) just switches to it instead of starting a second Claude. Without tmux, Claude runs in the current terminal.

Session numbers restart every day, so each tmux session records its session name and prompt date (tmux option `@session`). If `s<N>` is still open but runs another session, `s <N>` stops with a message instead of switching. Close the old one with `tmux kill-session -t s<N>`, then run `s <N>` again. A new start also refuses a branch whose handoff says `Status: done`: that name belongs to a finished session, so the prompt needs a new name.

| Keys | What they do |
| :- | :- |
| `Ctrl+b s` | List tmux sessions and pick one to switch to |
| `Ctrl+b d` | Detach: leave the session running in the background |
| `Ctrl+b x`, then `y` | Close the window (after `Finished. You can close this window.`) |

Follow and answer the session from claude.ai/code or the Claude app (Remote Control, session name = the session name). Permission prompts that still appear show up there too; for phone alerts, run `/config` once and enable push notifications for required actions.

**When the hook stopped listening** (the STOPPED LISTENING message): type `continue` in the session, or run `s <N> --resume`. Both start a new wait and deliver a reply that arrived meanwhile.

The first session after the kit lands on `{{MAIN}}` shows the workspace trust dialog once, listing the new allow rules; accept it in the terminal.
