# skills

Four skills for claude.ai: one that makes a chat the planning (coordinator) chat of the parallel-sessions method, and three that write the project documents it starts from.

| Skill | What it is for | Writes |
| :- | :- | :- |
| [`parallel-sessions`](parallel-sessions/SKILL.md) | planning and coordinating Claude Code sessions: prompts, starts, watching, answers, merges, delivery | prompts and replies on the `plan` branch |
| [`stack-decision`](stack-decision/SKILL.md) | choosing or confirming the stack, hosting and major libraries, with checked versions | `docs/stack.md` |
| [`project-prd`](project-prd/SKILL.md) | the PRD, in Hebrew, with a glossary of one English code name per term; one general PRD and one per milestone | `docs/prd.md`, `docs/prd/M<n>-<slug>.md` |
| [`data-model`](data-model/SKILL.md) | the data model from the PRD: a Postgres schema with a Mermaid ER diagram, or a logical ERD when the stack isn't Postgres | `docs/erd.md` |

The `docs/` files follow the [project-docs](../project-docs/) templates; `project-docs/templates/prd.md` is the project-prd skill's template word for word.

## Order in a new project

1. **parallel-sessions**, stage A: the repo, the one install script, access for the chat (its rule 3).
2. Stage B, the project documents, on a branch and through a PR:
   1. **stack-decision**: confirm the owner's default stack, or decide.
   2. **project-prd**: the general PRD with the glossary.
   3. **data-model**: the data model from the PRD.
   4. Milestones and the control document, from their templates (parallel-sessions writes them).
3. **parallel-sessions** again: the daily plan, sessions, and, per milestone, a milestone PRD (project-prd) shortly before it starts.

When the stack is neither the owner's default nor decided, the order is PRD, logical data model, stack, physical schema.

## parallel-sessions

[`parallel-sessions/SKILL.md`](parallel-sessions/SKILL.md) turns a claude.ai chat into the planning (coordinator) chat that drives Claude Code sessions through [sessions-kit](../sessions-kit/). It covers what the chat must do. The repo side (hooks, `start.sh`, handoffs, the `plan` branch) is documented in sessions-kit and in the Working method section of the repo's `CLAUDE.md`, so the skill points there and doesn't repeat it.

What it covers, each as a short rule with its reason:

- prompts go to `plan:prompts/<date>/<N>.md`, never into the chat; the chat gives one line and `s N`
- with session-autostart watching the repo, the chat starts sessions itself with a `go/<date>/<N>` marker and checks that they claimed their branch
- starting a project from zero: the chat checks what exists (repo, toolkit, channel) instead of assuming it, gives a newcomer a four-step checklist with the one-line install, verifies and merges the sessions-kit PR itself, and only then writes the project documents, in the order above
- the daily plan is a queue, with estimates from `stats.sh` data only
- lanes and parallelism (at most 2 feature sessions, foundation before fan-out)
- one topic per chat, dated chat names, friendly session numbers
- which session questions the chat answers itself and which go to the owner
- merging only on the owner's explicit approval word, and the closing line `Finished. You can close this window.`
- watching through check-ins scheduled into the chat (never a background command, never "I'm following" without one): stuck sessions, missed replies, STOPPED LISTENING, two check-ins always ahead, an early first check for plan-first sessions
- several coordinator chats on one repo, prompt dates after midnight, writing to `plan` safely, out-of-date head branches, needs between sessions and temporary wrappers, close of day
- one look at a published site is not proof of a failure; troubleshooting a window suspended by Ctrl+Z or closed before `done`
- delivering a milestone: a read-only acceptance run with a security checklist, then an annotated tag
- automated checks, real data and secrets, cleanup reminders, playbook capture, worktrees

**Planning needs sessions-kit in the repo**: a `plan` branch, `docs/sessions.md`, `scripts/session/start.sh`, `scripts/session/stats.sh` and the hooks. The chat also needs to read and push to that repo (for example a claude.ai project with the GitHub repo attached and a way to run `git`/`gh`). It doesn't assume either: without a repo, access or the kit, it starts with the getting-started checklist (rule 3), whose server step is the toolkit's one install script, [`add-project.sh`](../add-project.sh).

The skills are generic: no names of people, clients or repos. A few places say what the author uses: in parallel-sessions the approval word, a marker for playbook notes and a calendar for chat names; in stack-decision an example default stack. Pick your own and tell the chat once. project-prd writes the PRD in Hebrew (section 0 of the skill, and the Hebrew template); for another language, change that section and the template together, since `test.sh` keeps the template and `project-docs/templates/prd.md` identical.

## Install (upload to claude.ai)

Custom skills are uploaded by hand, one ZIP per skill, each holding its skill folder at its root.

```bash
./install.sh              # writes one ZIP per skill here (git-ignored)
./install.sh ~/Downloads  # or into another folder
```

That gives `parallel-sessions.zip`, `stack-decision.zip`, `project-prd.zip` and `data-model.zip`.

Then in claude.ai, as of November 2026, per Anthropic's Help Center ([Use skills in Claude](https://support.claude.com/en/articles/12512180-use-skills-in-claude), [How to create custom skills](https://support.claude.com/en/articles/12512198-how-to-create-custom-skills)):

1. Settings > Capabilities: turn on code execution ("Code execution and file creation", called "Create and edit files" in the newer layout). Skills need it.
2. Customize > Skills > **+** > **Create skill** > **Upload a skill**, and pick one ZIP. Repeat for each of the four.
3. Make sure each skill is toggled on.

The menu has moved before (older guides say Settings > Capabilities > Skills). Check those two Help Center pages for the current path before you follow these steps. On Team and Enterprise plans, an admin may need to allow user-created skills.

To update, run `./install.sh` again and upload each changed skill's new ZIP in place of the old one.

## Tests

```bash
./test.sh
```

It checks, offline (needs `python3` only):

- every `SKILL.md` frontmatter: a `---` block with `name` (lowercase and hyphens, at most 64 characters, the same as the folder) and `description` (at most 200 characters, the claude.ai limit)
- that relative links in every `.md` here resolve
- a scrub for private markers: home paths, emails other than the noreply address, claude.ai session, chat and project URLs, IP addresses, token prefixes
- that `project-docs/templates/prd.md` is the project-prd skill's general PRD template, byte for byte
- that every skill a `SKILL.md` names by "<name> skill" exists here
- that `install.sh` builds one ZIP per skill, each with `<name>/SKILL.md` at its root and nothing outside that folder
