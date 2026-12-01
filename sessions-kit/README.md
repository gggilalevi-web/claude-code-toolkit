# sessions-kit

Run several Claude Code sessions in parallel on one repo, each in its own branch and worktree, and talk to all of them through git: no terminal watching, no copy-paste between windows.

## The problem

One Claude Code session at a time is slow; several at once get messy fast. They step on each other's files, ask questions in terminals nobody is looking at, wait hours for an answer, and their work is spread over windows you have to keep open. The kit gives each session:

- **its own worktree and branch** (`../<repo>-<name>` on `s/<name>`), so sessions never share a checkout and the main checkout never changes branch;
- **one channel** for prompts, questions, plans and approvals: a `plan` branch you (or a planning chat that can read and write the repo) write, and one handoff file per session that the session writes;
- **a Stop hook that waits for your reply** and continues the session by itself when it arrives, for up to about 11 hours, and says so plainly when it stops listening;
- **guardrails**: no pushes to main, no force pushes, no plan mode or terminal questions, no reading `.env` files, `gh pr merge` always asks;
- **measured durations** (`stats.sh`), so estimates come from history instead of guesses.

## The flow

```
 you / planning chat                         Claude Code session (in ../<repo>-<name>)
 ───────────────────                         ─────────────────────────────────────────
 write plan:prompts/<date>/<N>.md  ──► s N ─► claims: handoffs/<name>.md, Status: in progress, push
                                              works, commits, pushes s/<name>
                                              question or plan? → "## Waiting for", Status: waiting, push
 read handoffs/<name>.md on s/<name>  ◄──────┘  ... Stop hook polls plan every 30 s ...
 write plan:replies/<name>/001.md  ─────────► hook delivers the reply; session continues
                                              done: checks, PR, "PR #n ready. Merge?", Status: waiting
 write "Approved, merge"  ──────────────────► session merges, removes its worktree, "Finished."
```

The plan branch is an orphan branch that is never merged. Prompts start with `Session: <name>`; optional header lines are `Lane:`, `Size: S|M|L` and `Estimate: <h>`. Full details for sessions and for you: [`kit/docs/sessions.md`](kit/docs/sessions.md) (installed as `docs/sessions.md`).

## What gets installed

| Path in your repo | What it is |
| :- | :- |
| `.claude/settings.json` | permissions (allow routine git/gh, deny main/force pushes, `.env` reads, plan mode; `gh pr merge` asks), the two hooks, `CLAUDE_CODE_STOP_HOOK_BLOCK_CAP=20` |
| `.claude/hooks/wait-for-reply.sh` | Stop hook: while the handoff says `Status: waiting`, polls `plan` for replies and continues the session |
| `.claude/hooks/no-terminal-questions.sh` | denies AskUserQuestion / ExitPlanMode and points to the handoff |
| `.claude/hooks/reviewer-bash-guard.sh`, `.claude/agents/fable-reviewer.md` | read-only reviewer subagent (Bash limited to one `git diff/log/show`) |
| `scripts/session/start.sh` | `s N`: worktree + branch from the prompt, tmux session `sN`, Claude with Remote Control |
| `scripts/session/stats.sh` | duration stats from merged `s/*` PRs → `plan:stats/sessions.tsv` |
| `scripts/session/config.sh` | this repo's main branch, remote and time zone (written once, then yours) |
| `docs/sessions.md`, `handoffs/_TEMPLATE.md` | the channel docs and the handoff template |
| `CLAUDE.md` | a "Working method" section between `<!-- sessions-kit:begin/end -->` markers, appended |
| branch `plan` | orphan branch with a README, created on the remote if missing |

Stack-specific extras (npm allow rules, database/Docker denies, a Vercel "deploy main only" file, pinning a model) are in [`optional/`](optional/README.md). They are not installed. Copy them by hand.

Optional add-on: [`session-autostart`](../session-autostart/) starts a released session by itself (a `go/<date>/<N>` marker on `plan`), so nobody has to type `s N` on the server.

## Requirements

- Linux (tested on Ubuntu), bash 4+, git, GNU coreutils (`date -d`).
- [GitHub CLI](https://cli.github.com/) `gh`, logged in (`gh auth status`), for PRs and `stats.sh`.
- Claude Code, logged in, with Remote Control (to follow sessions from claude.ai/code or the app).
- `jq` for the hooks' JSON output. Without it they fall back to plain exit codes.
- `tmux` (recommended): each session gets its own tmux session `s<N>`. Without tmux, Claude runs in the current terminal.
- The fable-reviewer subagent uses `model: fable`. Without access to that model, change the line in `.claude/agents/fable-reviewer.md` (for example to `model: inherit`).

## Install

Normally installed by the toolkit's one install script: `add-project.sh <repo>` at the toolkit root runs this installer for a repo, and installs the `s` command the first time (see the [root README](../README.md)). By hand:

```bash
git clone https://github.com/gggilalevi-web/claude-code-toolkit.git
cd claude-code-toolkit/sessions-kit
./install.sh ~/projects/my-repo            # or --dry-run first
```

The installer works in a temporary worktree, so your checkout stays where it is. It copies the kit, appends the Working method section to `CLAUDE.md`, creates the `plan` branch, commits on `sessions-kit-install`, pushes it and opens a PR. A file that already exists and differs is **kept**, and the installer shows the difference: merge it by hand, or re-run with `--force`. Running it again changes nothing. Options: `--dry-run`, `--no-pr`, `--force`, `--branch NAME`, `--tz ZONE`, `--here` (install into the given checkout's current branch, commit only).

Then the `s` command, opt-in:

```bash
./install-s-command.sh     # copies s.sh to ~/.local/share/sessions-kit/ and prints the line for your rc
```

It never edits your shell rc. Add the printed line yourself. `s` works in any repo with the kit, also from inside its session worktrees. Outside a repo it uses `$S_DEFAULT_REPO`.

After the PR is merged: write a prompt to `plan:prompts/<today>/1.md`, run `s 1` inside the repo, accept the workspace trust dialog once.

## Rules worth knowing

- **Never switch branches in a checkout that a service runs from.** The main checkout stays on main and clean. All branch work happens in worktrees: `start.sh` does it for sessions, and the installer does it for itself. Do the same by hand in any other repo: `git -C <repo> worktree add ../<repo>-<name> -b <branch> origin/main`.
- **A session that works in a second repo.** Permission rules match command text, not the repo a command runs in. So the main and force-push denies also apply in that other repo, which keeps it safe too. Pushing a non-`s/*` branch there prompts. What the session cannot do there, you push by hand: the first push of a new repo's main, anything that needs force, tags. The session lists those commands in its handoff.
- **Waiting has a limit.** Claude Code ends a turn after `CLAUDE_CODE_STOP_HOOK_BLOCK_CAP` consecutive Stop-hook blocks (default 8, about 7.5 h of waiting). The kit raises it to 20 (in `settings.json` and in `start.sh`), and the hook stops at 13 waits (about 11 h). Either way, the last message says **STOPPED LISTENING** and what to type: `continue` in the session, or `s N --resume`.
- **Replies are instructions, CLAUDE.md wins.** A reply can't override the repo's rules, and "Approved, merge" in a reply is the merge approval.

## Planning from data

```bash
scripts/session/stats.sh --no-write    # print only
scripts/session/stats.sh               # also refresh plan:stats/sessions.tsv
```

For every merged PR from an `s/<name>` branch, `stats.sh` reads two durations. `work_h` runs from the claim commit to the PR opening. `review_h` runs from the PR opening to the merge. It also reads changed files and lines, and the prompt's `Lane:`/`Size:`/`Estimate:`. It prints n, median, p25 and p75 per lane × size. Spans over 10 h count as overnight waits and are excluded. Without a declared size, size comes from changed lines: S < 300, M 300–1499, L 1500+. For prompts with an `Estimate:`, it also prints estimate vs actual and the median ratio, which is the planner's bias. The planner copies the matching median into the next prompt's `Estimate:`.

## Uninstall

Nothing outside the repo is changed except what you added yourself. To remove the kit from a repo:

1. Delete the installed files: `.claude/hooks/{wait-for-reply,no-terminal-questions,reviewer-bash-guard}.sh`, `.claude/agents/fable-reviewer.md`, `scripts/session/{start,stats,config}.sh`, `docs/sessions.md`, `handoffs/_TEMPLATE.md`. Remove the kit's entries from `.claude/settings.json`, or the file if the kit created it.
2. Delete the block between `<!-- sessions-kit:begin` and `<!-- sessions-kit:end -->` in `CLAUDE.md`.
3. Optional: delete the plan branch (`git push origin --delete plan`, from your own terminal; sessions can't) and old session worktrees (`git worktree list`, `git worktree remove ../<repo>-<name>`). Per-worktree reply state lives in `.git/worktrees/<name>/session-channel/` and goes with the worktree.
4. The `s` command: remove the line from your shell rc and `~/.local/share/sessions-kit/`.

## Tests

```bash
./test.sh                     # offline: throwaway repos, local bare remotes, stub gh/claude/npm
bash tests/live-cap-check.sh  # live: does the settings.json env value reach Claude Code's cap? (a few haiku turns)
```

`test.sh` covers: `bash -n` on every script, install (files, CLAUDE.md, plan branch, PR call, kept/`--force`/`--dry-run`, idempotency), `start.sh --dry-run` with and without `package.json`/`.env`, the `s` command, the hooks with fake inputs (reply delivery, re-arm, block cap, the stop message), `stats.sh` with a fake gh, the tmux handling of `start.sh`, and that the copy installed at the toolkit root matches the kit.

This repo uses the kit itself: the root `.claude/`, `scripts/session/`, `docs/sessions.md` and `CLAUDE.md` are an install of it.
