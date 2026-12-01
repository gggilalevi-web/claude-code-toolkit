# Session: skills-full-method
- Lane: Shared (the skills folder, its installer, tests and READMEs)
- Branch: s/skills-full-method
- Allowed scope: skills/**; README.md and GETTING-STARTED.md where they describe the skills; project-docs/README.md, project-docs/test.sh, project-docs/templates/**; add-project.sh's skill-upload message and its root test.sh lines (reply 001)
- IDs: skills-full-method
- Status: waiting
<!-- Status values: in progress | waiting | done | blocked. "waiting" = questions below, reply comes via the plan branch. -->

## Waiting for
1. PR #10 ready: https://github.com/gggilalevi-web/claude-code-toolkit/pull/10. Merge? Recommendation: yes. After the merge, re-upload the four skill ZIPs to claude.ai (Open item 1); Open items 2-4 are your decisions, each with a recommendation.

## Log
- claimed; plan written
- reply 001 received (plan approved; Ctrl+Z fix by SIGCONT; one glossary cell; add-project.sh message allowed)
- Part A, Part B, templates, tests, docs done; all checks pass
- fable-reviewer pass: 15 findings; 12 fixed, 3 left for the owner (Open items 2-4); all checks pass again
- PR #10 opened, waiting for merge approval

## What changed
- **skills/parallel-sessions/SKILL.md** (numbering of rules 1-16 unchanged):
  - rule 3 stage B: document order with the skill that writes each (stack → PRD with glossary → data model → milestones and control); undecided non-default stack: PRD → logical data model → stack → physical schema.
  - rule 5: close of day = merged, or pushed with the handoff updated; nothing only in a worktree.
  - rule 6: "Needs from others" collected into one follow-up session per lane; local wrappers for unmerged dependencies, tracked and closed before the acceptance run.
  - rule 7: several coordinator chats on one repo (own sessions only, read the `plan` log first, ask the owner on cross-chat dependencies).
  - rule 8: prompt folder = local date in `SESSIONS_TZ`; after midnight, new date, numbering from 1.
  - rule 10: out-of-date head branch → update-branch API, wait for checks, merge; never force-push a session's branch from the chat.
  - rule 11: first bullet rewritten: watching = check-ins scheduled into the same chat (~10 min while working, 2-3 min after a reply or go marker), never "I'm following" without one, say so if there is no scheduling tool.
  - rule 16: writing to `plan` (worktree of origin/plan, fetch first, no force push, refresh the tracking ref after pushing, and why).
  - new 17 (one look is not proof of a failure), 18 (troubleshooting: Ctrl+Z via `kill -CONT` on stopped `claude` processes, checking the branch for pushes first, Ctrl+_ is undo; window closed before `done`; points to docs/sessions.md for the rest), 19 (delivering a milestone: read-only acceptance run with the security checklist, annotated tag, point tags, revert only, protect `main`).
  - The process name `claude` in rule 18's command was verified on this server (`ps -eo comm=` shows `claude` for every session).
- **Three new skills** from the plan-branch drafts: `skills/project-prd`, `skills/data-model`, `skills/stack-decision`. Content kept; changes: the glossary example cell (reply 001); data-model writes only `docs/erd.md` (title `# ERD: <Project>`); stack-decision's template gains environments (variable names only) and `## 9. Changes`, plus an order-in-a-new-project paragraph; cross-references by skill name.
- **project-docs/templates**: `prd.md` is now the project-prd general PRD template byte for byte (Hebrew); `erd.md` and `stack.md` follow their skills' sections; `milestones.md` uses stories, a milestone PRD line and the delivery note; `control.md` gains "Temporary wrappers" (rule 6). `project-docs/test.sh` and README updated.
- **skills/test.sh**: every skill's front matter, links, a wider scrub (home paths, emails other than noreply, claude.ai session/chat/project URLs, IPv4, token prefixes), PRD template = skill block, named skills exist, one ZIP per skill with nothing outside its folder. Negative cases tried by hand: each scrub marker and a changed prd.md fail the test.
- **After the review**: project-prd and data-model descriptions quoted (they contain `: `, invalid as plain YAML) and test.sh now fails on an unquoted `: `; rule 19's acceptance report goes into the session's handoff (a Read-only session changes nothing else); rule 10 tells the session to `git pull` after an update-branch; rule 16 gives the commands; rule 18 says the command continues every stopped `claude` process of the user, and limits "fg doesn't work" to tmux windows; stack-decision fit checks 5-6 phrased against the recorded default, not the author's setup; the scrub blanks allowed forms instead of dropping lines and covers more token prefixes; the PRD check compares bytes; the cross-reference check reads plural and backticked names; stack.md headings equal the skill's; the milestone PRD's section 5 is named as the acceptance run's list.
- **skills/install.sh**: message for uploading each ZIP. **skills/README.md**: the four skills, their order in a new project, upload of four ZIPs.
- **README.md, GETTING-STARTED.md** (Hebrew): four skills, one ZIP each. **add-project.sh**: only the skill-upload message (plural); root `test.sh`: the three lines that check it.

## What to test
- Upload the four ZIPs to claude.ai and check each is listed and toggled on (needs the owner's account; the session can't log in).

## Open items
1. **After merge, the owner re-uploads the skill ZIPs to claude.ai**: `skills/install.sh ~/Downloads`, then upload all four (parallel-sessions replaces the old one; stack-decision, project-prd, data-model are new). If the author's private skills with the same purpose are also enabled, turn those off in the same chat project to avoid two skills answering the same request.
2. **Branch history (public).** The first two handoff commits on this branch quote the original glossary cell (`בעל עסק שמשלם על פרסום`) with an English translation. A squash merge keeps it off `main`, but the PR's commit list shows it, and the same text is in the drafts on the public `plan` branch. Recommendation: accept it (it names no one); otherwise, removing it needs a branch recreated by the owner (sessions can't force-push), plus removing `drafts/` from `plan`.
3. **Kept word for word, as reply 001 asked:** the milestone PRD template's "סופרים רק את ימי העבודה של בעלת הפרויקט" and the feminine owner forms, and the remaining examples (`הקפאה | freeze`, notes on a client or a property, `region_id`). The reviewer called them author-flavoured; none names a person, client or product. Recommendation: keep.
4. **Deviations from the plan:** `project-docs/templates/control.md` changed (the plan said unchanged): a "Temporary wrappers" table, because rule 6 says to track the wrappers in the control document. Rule 16's reason (a stale tracking ref and the Stop hook) is kept as reply 001 / the prompt stated it; the reviewer could not reproduce it from the kit's hook, so it may be worth a check later.

## Needs from others
- None.
