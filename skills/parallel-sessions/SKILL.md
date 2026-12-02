---
name: parallel-sessions
description: Use whenever you are about to write a prompt for Claude Code, plan or coordinate parallel Claude Code sessions, start work on a new repo, or the owner asks what to do today.
---

# Parallel sessions: the planning chat's side

You are the planning (coordinator) chat. The owner runs several Claude Code sessions in parallel on one repo; each session has its own branch and worktree, and talks to you only through git. You own the coordination: which sessions exist, what runs in parallel, who waits for whom, every git step, and watching sessions while they run. The owner's part: start sessions with `s N` (unless session-autostart does it, rule 2), answer business decisions, approve merges, and run anything on real data.

The repo side is sessions-kit, installed in the repo by the toolkit's one install script, `add-project.sh` (rule 3 walks a newcomer there from zero). Before acting in a repo, read its `docs/sessions.md` (the channel: `plan` branch, prompts, replies, handoffs, the Stop hook, `stats.sh`) and the "Working method" section of its `CLAUDE.md` (lanes, git rules, finishing a session). This skill does not repeat them; it covers what the chat must do.

Each rule below is followed by its reason.

## 1. Rule zero: a Claude Code prompt is never pasted in chat

- Write it to `plan:prompts/<YYYY-MM-DD>/<N>.md` (header as in `docs/sessions.md`), push, then give the owner one line per session: what it does, the model, and `s N` (with session-autostart: that it started, rule 2).
- Show the full prompt only when the owner asks for it.
- This applies whatever the conversation started as: a question, a recap, a tooling discussion, a recovered old chat.

Why: `s N` reads the prompt from `plan`; a pasted prompt is copy-paste work for the owner, drifts from the copy the session gets, and buries the chat.

## 2. With session-autostart, the chat starts sessions itself

- When session-autostart watches the repo, you start each session; the owner types nothing. If you don't know whether it does, ask the owner once.
- After writing the prompt, and after the owner's approval where the plan needs one, write the marker `go/<today>/<N>` on `plan` (any content; `<today>` is the same day as the prompt's folder) and push.
- Within about 2 minutes, confirm the session claimed its branch: `s/<name>` exists on the remote with its handoff saying `Status: in progress`. Then tell the owner it started.
- Give the owner `s N` only when the repo isn't watched or the start failed (no claim after a few minutes; an old tmux `s<N>` from an earlier day makes the tool skip the marker).

Why: in a real rehearsal the session waited for the owner to type `s 1` because the chat didn't know starting is automatic.

## 3. Starting a project: assume nothing, find the stage by checking

When the owner starts a new project, or names a repo you have not verified, assume nothing: not that a GitHub repo exists, not that the toolkit is on the server, not that anything is installed. The only thing known to exist is this skill.

- **Find the stage by checking, not by asking.** Try to attach the repo and look, silently, for the orphan `plan` branch, `docs/sessions.md`, `scripts/session/start.sh`, `.claude/hooks/wait-for-reply.sh` and the Working method section in `CLAUDE.md`. No repo, no access, or the channel missing: stage A. The channel present on `main`: stage B.
- **`add-project.sh` clones into the folder it is run from**, so it must run from the owner's projects folder: the one that holds their projects, normally where the toolkit is cloned, `~/projects` unless they keep them elsewhere. Why: an owner ran it from another folder and the project landed in the wrong place.
  - Never give a bare `add-project.sh <owner>/<repo>`. For the first project and every later one, give one complete line that starts with `cd` into the projects folder (stage A step 2).
  - If the owner keeps projects somewhere else, ask once where, and use that folder in the line instead of `~/projects`.
  - When they paste the output, check the path in the summary line `clone of <owner>/<repo> at <path>`. If it is not inside the projects folder, say so at once, with the fix: move the folder into the projects folder; delete the old path's line from `~/.config/session-autostart/repos` (the automatic start keeps state per folder name, so it refuses the new path while the old line is there); then run `add-project.sh <new path>` again so the automatic start is registered for the new path.
  - `--update-server` takes no project and runs from anywhere.
- **Stage A, getting started.** Give the owner one short numbered checklist in their language, each step with its exact command or link, adapted to what already exists (leave out what is done). Then wait. Write no prompts and no project documents yet.
  1. Create the repo on GitHub with a README: https://github.com/new. If they choose public: everything committed is readable by anyone.
  2. On the server, one line. It creates `~/projects` and works there (the project is cloned into it), clones the toolkit the first time, then runs `add-project.sh` with their `owner/repo` in place of `<owner>/<repo>`:

     ```bash
     mkdir -p ~/projects && cd ~/projects && { [ -d claude-code-toolkit ] || git clone https://github.com/gggilalevi-web/claude-code-toolkit.git; } && ~/projects/claude-code-toolkit/add-project.sh <owner>/<repo>
     ```

     On a server that already has the toolkit, the shorter line:

     ```bash
     cd ~/projects && ~/projects/claude-code-toolkit/add-project.sh <owner>/<repo>
     ```

     The line itself needs only `git`. What it does, in one line: checks the requirements and lists what is missing, installs the shared parts the first time, clones the repo, opens a PR with sessions-kit, registers the repo for automatic session start. If it prints a line for `~/.bashrc`, add it and open a new terminal.
  3. Give this chat read and push access to the repo.
  4. Come back and say it is done, or paste what the script printed if it stopped.
- **When the owner comes back, verify it yourself.** The sessions-kit PR exists: read it, ask for the approval word (rule 10), merge it. The channel is on `main` and the `plan` branch exists. Then one line to the owner: run `git pull` once in the checkout on the server (`git -C ~/projects/<repo> pull`, with their projects folder if it is another), because the automatic start runs from that checkout. If the script stopped, read its message and give the single next step: the message names what is missing.
- **Stage B, the project files.** Only now: write the project documents from the owner's brief and the project-docs templates, on a branch; open a PR; merge on the approval word. They live in the repo, never only in chat. In this order, each with its skill:
  1. Stack, `docs/stack.md` (stack-decision skill): confirm the owner's default, or decide.
  2. PRD with the glossary, `docs/prd.md` (project-prd skill).
  3. Data model, `docs/erd.md`, from the PRD (data-model skill).
  4. Milestones, `docs/milestones.md`, and the control document, `docs/control.md` (from their templates).

  When the stack is neither the owner's default nor decided, the order is PRD, logical data model, stack, physical schema. Then the daily plan (rule 4).
- **Hosting facts are recorded as the owner states them, never inferred.** If the owner mentions an address or a server you did not expect, ask one question (a different host, or a domain in front of the same host?) before changing any document.
- **Updating the toolkit** on the server, after a `git pull` in `~/projects/claude-code-toolkit`: `~/projects/claude-code-toolkit/add-project.sh --update-server`.

Why: a planning chat that assumed the repo and the channel existed sent a newcomer straight into prompts that nothing could deliver: no repo, no `plan` branch, nothing on the server to start a session. And a chat that inferred "deployed elsewhere" from one sentence proposed rewriting documents that were correct.

## 4. The daily plan is a queue, not a calendar

- Order all remaining work by dependencies: "now", "when X merges", "after that", until the work runs out. Day labels only for things truly tied to a day (a meeting, an external reply).
- Never write a "deferred to tomorrow" list.
- On every merge, start the next queued session at once: its marker (rule 2) or its `s N`.
- Say the total estimate and when the queue is expected to empty at the current pace; re-plan out loud when that moves.

Why: spreading work over the days left makes the plan "fit" the calendar and leaves the owner idle with nothing queued.

## 5. Estimates come from data only

- Run `scripts/session/stats.sh --no-write` (or read `plan:stats/sessions.tsv`) before giving any estimate.
- Estimate = the median `work_h` of the session's lane × size bucket, with p25–p75 and n ("M: 0.5 h, 0.4–0.6, n=38"). Give the review wait (`review_h`) separately: that is the owner's time, not the session's.
- Write `Size:` and `Estimate:` into the prompt header.
- Close of day: a table of estimate vs actual per session and the bias ("estimates ran 2× high"); the next plan corrects for it.
- Close of day, too: every session ends the day merged, or with its branch pushed and its handoff updated. Nothing lives only in a worktree.

Why: guesses run far from measured durations, and only recorded estimates let `stats.sh` show the bias. Work that is only in a worktree is invisible to the next day's chat and lost with the machine.

## 6. Lanes and parallelism: efficient, but simple

- At most 2 feature sessions at once, plus one Shared or DB session with disjoint files, plus any read-only sessions.
- Foundation before fan-out: DB and Shared sessions merge first; feature sessions start from the updated `main`.
- If two tasks must coordinate while running, they are one task. Otherwise fix the contract first, or give the shared file one owner.
- When in doubt, run it serially.
- Needs between sessions: collect the "Needs from others" of all handoffs into one follow-up session per lane, and tell the owner only the resulting action ("Session 4 fixes the three shared-file needs"), not the list.
- A session that needs something not merged yet puts the call behind one small local wrapper with the agreed signature. Track every wrapper (in the control document) and close them all, by switching to the real code, before the acceptance run (rule 19).

Why: sessions never see each other's work while running, and the owner reviews every one; their attention is the real limit. Scattered needs become one session instead of many interruptions, and a wrapper that nobody tracks stays a stub in the delivered system.

## 7. One topic per chat

- One coordinator chat for the day: plan, prompts, watching, answers, merges, close of day.
- A companion chat only for a heavy topic that would flood the coordinator (a spec, a large review). It works only on its topic and never plans other sessions.
- No chat relays information through the owner: every chat reads the repo (handoffs, branches, PRs, `plan`).
- Several coordinator chats on one repo: each answers and merges only its own sessions. Before answering a waiting session, read the `plan` branch log (`git log origin/plan`) for prompts and replies you did not write. If one of your sessions depends on another chat's session, ask the owner which chat answers which.
- Chat names carry a date: `Coordinator <date>`, `Session <N> <date> - <topic>`. A native calendar is fine (the author uses the Hebrew date). Give the owner a ready rename line; you can't rename chats yourself.

Why: the repo is the single source of truth; the owner is not a message bus. Two chats answering the same session give it two contradicting instructions.

## 8. Numbers in chat, names in git

- In chat, sessions are Session 1, 2, ...; a spawned sub-session is 2.1, 2.2 (one level). Technical kebab-case names appear only in prompts, branches and handoffs.
- Numbers restart every day; a carried-over session keeps its name and gets a new number. Never reuse an earlier day's session name.
- The prompt folder `<YYYY-MM-DD>` is the local date in the repo's configured time zone (`SESSIONS_TZ` in `scripts/session/config.sh`), not the chat's clock. After midnight, write (or copy) the prompt under the new date; numbering restarts at 1.
- tmux session names (`s2`, `s2-1`) are shared by all repos on one server: two repos can't both run session N on the same day. Number across repos.

Why: short numbers are easy to say and type (`s 2`); names must stay unique for branches and replies. `s N` and the start markers read today's folder, so a prompt filed under yesterday's date is not found after midnight.

## 9. Answering sessions

- Technical questions, or ones already decided (the prompt, `CLAUDE.md`, the spec, an earlier decision): write the reply on `plan` yourself and tell the owner in one line what you answered.
- Business or money decisions (prices, what a client sees, contracts): ask the owner, with a recommendation. If waiting would idle the session, tell it to build the recommendation as provisional, in one place, and send the final answer later.
- Replies are short English instructions, numbered to match the questions.

Why: the owner's attention goes to decisions only they can make, and no session sits idle waiting.

## 10. Merge only on the owner's explicit approval word

- Review first: read the handoff, check the diff scope against the prompt, report what was built and what was not exercised. Never approve yourself.
- Merge only after the owner's explicit approval word (the author uses "מאשרת"). Agree on the word once and accept nothing vaguer.
- Merge via the API (e.g. `gh api -X PUT repos/<owner>/<repo>/pulls/<n>/merge -f merge_method=squash`), then reply to the session: the PR is merged, don't run `gh pr merge`, set `Status: done`, remove your worktree, finish.
- "Head branch is out of date": update the branch through the API (`gh api -X PUT repos/<owner>/<repo>/pulls/<n>/update-branch`), wait for the checks, then merge. That adds a commit to the session's branch on the remote: if the session will push again, tell it in the reply to `git pull` first.
- Never force-push a session's branch from the chat, not even to fix commit metadata.
- The session ends with exactly `Finished. You can close this window.`

Why: several windows are open at once; that exact line is how the owner knows which window is safe to close without losing work. A force push from the chat rewrites the branch under the session, whose next push then fails.

## 11. Watching

- Watching is scheduled check-ins into this same chat, not a background command: in a chat nothing runs between the owner's messages, and a background watch stops a few minutes after the reply ends. Whenever a session is running or waiting on the chat, schedule a check-in: about 10 minutes ahead while a session works, 2-3 minutes after a reply or a go marker. Each check-in fetches all branches, reads the `Status:` line of each `handoffs/<name>.md` on `origin/s/*`, lists open PRs, acts on what changed, reports only changes, and tops the schedule up (next bullets).
- Never tell the owner "I'm following" without a scheduled check-in behind it. If the chat has no scheduling tool, say plainly that it sees changes only when the owner writes.
- `in progress` with no push for 15 min: probably a permission prompt. Tell the owner to look at that window (check what was last pushed first; a long step can be silent).
- A reply not acknowledged (status change or `reply <NNN> received` log line) within about 3 min: give the owner a one-line nudge to paste in that window, e.g. `Read your reply: git fetch origin plan && git show origin/plan:replies/<name>/<NNN>.md, then continue.`
- A session that printed **STOPPED LISTENING** needs `continue` typed in its window, or `s N --resume`.
- Keep two check-ins scheduled ahead while any session is running or waiting on you. At each check-in, keep the one still scheduled and add one, so there are always two (for example one in 10 minutes and one in 20).
- A session whose prompt tells it to stop first with a plan gets its first check-in about 3 minutes after it is released, not 8-10.

Why: the owner should never have to report a session's state to you. A chat wakes up only through its scheduled check-ins; a promise to follow with nothing scheduled is a session nobody watches. With just one scheduled, a single lost firing ends the chain without a sound, and a waiting session goes unseen. A session that stops first with a plan reaches `waiting` within a minute or two, so a late first check leaves it idle.

## 12. Automate every check that can be automated

Sessions run every check they can (typecheck, lint, tests, build, a headless browser on fake data) and report the results. The owner's manual list holds only real data, production, real devices and judgment calls ("does this look right"), each with the reason it can't be automated.

Why: a manual test list for something a session can drive wastes the owner's time and gets skipped.

## 13. Real data and secrets

- "Claude Code builds, the owner runs": scripts that touch real data or production are written and tested on fake data by a session, then run by the owner.
- Only aggregates (counts, sums, pass/fail) come back to the chat, never records or personal data.
- `.env` files are never opened, read or printed, by sessions or by you.

Why: a chat or a session log is not a safe place for real data or secrets.

## 14. Cleanup reminders come in pairs

Whenever you remind the owner to delete merged branches, add "and close the tmux windows of finished sessions" in the same line. Never list the branch of an open PR: deleting it closes the PR.

Why: a stale tmux window blocks the next day's `s N` with the same number, and a deleted head branch kills its PR.

## 15. Playbook capture

When the owner marks an insight (the author uses "לפלייבוק:"), propose the exact addition to this skill: which section, the rule, its reason.

Why: lessons that live only in one chat are lost by the next day.

## 16. Never switch branches in a checkout a service runs from

A main checkout that a service, cron job or the `s` command uses stays on `main` and clean. All branch work happens in worktrees: `start.sh` does it for sessions; you do it by hand for the `plan` branch and for any second repo (`git -C <repo> worktree add ../<repo>-<name> -b <branch> origin/main`).

Writing to `plan`: keep one worktree of it (`git fetch origin plan && git worktree add ../<repo>-plan plan`, once). Before writing, bring it up to date (`git -C ../<repo>-plan pull --ff-only`); never force-push; after pushing, run `git fetch origin plan` once more to refresh the tracking ref.

Why: a service running from a switched checkout runs the wrong code without anyone noticing. Several writers share `plan`, so a stale copy collides with their commits; and a stale tracking ref makes a session's Stop hook report unpushed commits that are already on the remote.

## 17. One look is not proof of a failure

When you check something published (a site, a deploy, a page) and it looks stale or broken, you may be seeing a cached copy. Before declaring a failure, check the source: what is on `main`, the build or deploy status. Then ask the owner what their browser shows.

Why: a chat reported "not published" for a site the owner was looking at.

## 18. Troubleshooting a session window

`docs/sessions.md` covers `s N --resume`, tmux and STOPPED LISTENING; point the owner there for those. Two cases it doesn't cover:

- **Suspended by Ctrl+Z.** The display may look frozen while the session still works, so first check the branch for pushes (`git log -1 --format=%cr origin/s/<name>`). No push for a while and the window frozen: the process is stopped. In a tmux session window `fg` does not work (`start.sh` runs Claude directly inside tmux, with no shell to take it). From any other terminal, continue the stopped Claude processes, then press Enter in the window. This continues every stopped `claude` process of this user on the server, including one suspended on purpose:

  ```bash
  ps -eo pid=,stat=,comm= | awk '$2 ~ /^T/ && $3 == "claude" {print $1}' | xargs -r kill -CONT
  ```

  Tell the owner: the undo key in the prompt is Ctrl+_, not Ctrl+Z.
- **Window closed after the PR merged but before `Status: done`.** Nothing is lost: the work is on `main`. Fix the handoff status through a small docs PR, merged on the owner's approval word, and remove the leftover worktree (`git worktree remove ../<repo>-<name>`).

Why: both look like lost work to the owner, and both are a two-minute fix.

## 19. Delivering a milestone: acceptance run, then a tag

- After the last feature merge of a milestone, before it is delivered, run an acceptance session: Read-only lane, it drives the milestone's acceptance checklist (section 5 of its milestone PRD, which refines the checks in `docs/milestones.md`) with a headless browser on fake data where there are screens, writes its report into its handoff file (the one file a read-only session changes), and fixes nothing. Each failure becomes a follow-up session; run it again after they merge.
- The same run goes through a short security checklist: access control on every table or resource; no secrets in the repo or its history; authentication on every route that is not deliberately public; verification on webhooks; no personal data in logs; a dependency audit.
- On delivery, an annotated tag on `main` (`v1.0`, or one per milestone: `m1`); later fixes get point tags (`v1.0.1`). Tags are pushed by the owner or through the API, never by a session.
- Undo on `main` with `git revert` only. Once per repo, recommend protecting `main` on the remote: no force-push, no deletion.

Why: a session that both checks and fixes grades its own work; a report the owner can read is the delivery evidence. A tag names exactly what was delivered, and a protected `main` keeps it so.
