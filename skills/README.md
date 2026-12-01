# skills

Skills for claude.ai that teach the chat side of the parallel-sessions method.

## parallel-sessions

[`parallel-sessions/SKILL.md`](parallel-sessions/SKILL.md) turns a claude.ai chat into the planning (coordinator) chat that drives Claude Code sessions through [sessions-kit](../sessions-kit/). It covers what the chat must do. The repo side (hooks, `start.sh`, handoffs, the `plan` branch) is documented in sessions-kit and in the Working method section of the repo's `CLAUDE.md`, so the skill points there and doesn't repeat it.

What it covers, each as a short rule with its reason:

- prompts go to `plan:prompts/<date>/<N>.md`, never into the chat; the chat gives one line and `s N`
- with session-autostart watching the repo, the chat starts sessions itself with a `go/<date>/<N>` marker and checks that they claimed their branch
- starting a project from zero: the chat checks what exists (repo, toolkit, channel) instead of assuming it, gives a newcomer a four-step checklist with the one-line install, verifies and merges the sessions-kit PR itself, and only then writes the project documents
- the daily plan is a queue, with estimates from `stats.sh` data only
- lanes and parallelism (at most 2 feature sessions, foundation before fan-out)
- one topic per chat, dated chat names, friendly session numbers
- which session questions the chat answers itself and which go to the owner
- merging only on the owner's explicit approval word, and the closing line `Finished. You can close this window.`
- background watching: stuck sessions, missed replies, STOPPED LISTENING, two check-ins always scheduled ahead, an early first check for plan-first sessions
- automated checks, real data and secrets, cleanup reminders, playbook capture, worktrees

**Planning needs sessions-kit in the repo**: a `plan` branch, `docs/sessions.md`, `scripts/session/start.sh`, `scripts/session/stats.sh` and the hooks. The chat also needs to read and push to that repo (for example a claude.ai project with the GitHub repo attached and a way to run `git`/`gh`). It doesn't assume either: without a repo, access or the kit, it starts with the getting-started checklist (rule 3), whose server step is the toolkit's one install script, [`add-project.sh`](../add-project.sh).

The skill is generic: no names of people, clients or repos. Two places say what the author uses (the approval word and a marker for playbook notes). Pick your own and tell the chat once.

## Install (upload to claude.ai)

Custom skills are uploaded by hand as a ZIP that holds the skill folder at its root.

```bash
./install.sh              # writes parallel-sessions.zip here (git-ignored)
./install.sh ~/Downloads  # or into another folder
```

Then in claude.ai, as of November 2026, per Anthropic's Help Center ([Use skills in Claude](https://support.claude.com/en/articles/12512180-use-skills-in-claude), [How to create custom skills](https://support.claude.com/en/articles/12512198-how-to-create-custom-skills)):

1. Settings > Capabilities: turn on code execution ("Code execution and file creation", called "Create and edit files" in the newer layout). Skills need it.
2. Customize > Skills > **+** > **Create skill** > **Upload a skill**, and pick the ZIP.
3. Make sure the skill is toggled on.

The menu has moved before (older guides say Settings > Capabilities > Skills). Check those two Help Center pages for the current path before you follow these steps. On Team and Enterprise plans, an admin may need to allow user-created skills.

To update the skill, run `./install.sh` again and upload the new ZIP in place of the old one.

## Tests

```bash
./test.sh
```

It checks, offline (needs `python3` only):

- the `SKILL.md` frontmatter: a `---` block with `name` (lowercase and hyphens, at most 64 characters, the same as the folder) and `description` (at most 200 characters, the claude.ai limit)
- that relative links in every `.md` here resolve
- that no personal paths, emails or session URLs appear
- that `install.sh` builds a ZIP with `<name>/SKILL.md` at its root
