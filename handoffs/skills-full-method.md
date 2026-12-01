# Session: skills-full-method
- Lane: Shared (the skills folder, its installer, tests and READMEs)
- Branch: s/skills-full-method
- Allowed scope: skills/**; README.md and GETTING-STARTED.md where they describe the skills; project-docs/README.md, project-docs/test.sh, project-docs/templates/**
- IDs: skills-full-method
- Status: in progress
<!-- Status values: in progress | waiting | done | blocked. "waiting" = questions below, reply comes via the plan branch. -->

## Waiting for
1. **Plan, Part A (parallel-sessions/SKILL.md).** Existing rules keep their numbers; three new rules go at the end.
   - Point 1 (scheduled check-ins): rule 11, first bullet rewritten (schedule a check-in in the same chat: ~10 min while a session works, 2-3 min after a reply or a go marker; each check-in fetches, acts, tops up to two ahead; never say "I'm following" without one; no scheduling tool = say the chat only sees changes when the owner writes). The two-ahead and plan-first bullets stay. Why updated.
   - Point 2 (one look is not proof): new rule 17.
   - Point 3 (several coordinator chats): rule 7, new bullets.
   - Point 4 (dates): rule 8, new bullet (prompt folder = local date in the repo's time zone, `SESSIONS_TZ`; after midnight write/copy under the new date, numbering restarts at 1).
   - Point 5 (writing to plan): rule 16, new bullet (worktree of origin/plan, fetch before writing, never force-push, refresh the tracking ref after pushing, and why).
   - Point 6 (merging details): rule 10, two bullets.
   - Point 7 (needs between sessions, local wrappers): rule 6, new bullets.
   - Point 8 (close of day): rule 5, next to the estimate-vs-actual table.
   - Point 9 (troubleshooting a window): new rule 18. docs/sessions.md covers `--resume`, tmux and STOPPED LISTENING but not Ctrl+Z or a window closed before `done`, so the rule covers those two and points to docs/sessions.md for the rest. Ctrl+Z: the branch stops getting pushes (`git log -1 --format=%cr origin/s/<name>`); resume with `tmux send-keys -t s<N> fg Enter` from any terminal, or attach and type `fg`.
   - Points 10 + 11 (versions, acceptance run, security checklist): new rule 19 "Delivering a milestone": acceptance run (read-only session, report file, fixes nothing, failures become follow-up sessions, the security checklist), then an annotated tag; point tags for fixes; revert only; protect main on the remote once per repo.
   - Rule 3 stage B: the document order and which skill writes each: stack (stack-decision) → PRD with glossary (project-prd) → data model (data-model) → milestones and control document (from the templates, by the chat). Non-default, undecided stack: PRD → logical data model → stack → physical schema.
   Recommendation: approve.
2. **Plan, Part B (three skills).** Copy the drafts to skills/project-prd, skills/data-model, skills/stack-decision; the PRD templates stay word for word except question 3. Changes I'd make, each small:
   - data-model: output is `docs/erd.md` only (drop "or docs/schema.md"), and its template title becomes `# ERD: <Project>` to match the file. Why: one file name across the kit.
   - stack-decision: the output template gains environment names (variables named only, never values) in section 3, and a `## 9. Changes` table (Date / Area / Decision / Why / Replaces), so the template's rule "a change is a new dated row, not an edit" survives. Why: sessions rely on that history.
   - Cross-references by skill name (project-prd, data-model, stack-decision, parallel-sessions).
   - Templates: prd.md = the skill's general PRD template, byte for byte (a check in skills/test.sh fails if they drift). erd.md and stack.md get the skill's section list, as headings with one-line guidance comments (erd.md keeps its Mermaid example). milestones.md: "Features: F1" → "Stories: US-001 from prd.md" plus a "Milestone PRD: docs/prd/M1-<slug>.md" line and a note that delivery = acceptance run + tag. control.md unchanged. project-docs/test.sh and README updated for the Hebrew glossary heading (`| מונח | שם בקוד | משמעות |`).
   - install.sh already builds one ZIP per skill folder; kept, with its message listing the four ZIPs. test.sh: front matter, links, ZIP layout per skill, prd template = skill block, and a wider scrub on `*.md` under skills/: home paths, `/Users/`, emails other than noreply, claude.ai session/chat/project URLs, IPv4 addresses, token prefixes (`ghp_`, `github_pat_`, `sk-ant-`).
   - skills/README.md: the four skills, order of use, upload of four ZIPs. Root README and GETTING-STARTED: one short line each ("four ZIPs").
   Recommendation: approve.
3. **Private detail in the PRD template.** The glossary example row says `לקוח | client | בעל עסק שמשלם על פרסום` ("a business owner who pays for advertising"): that describes one business model. Change only that cell to `מי שמזמין שירות מהעסק` and keep the rest of both templates exactly. Recommendation: yes, change that one cell. (The other examples — notes on a client or a property, region_id — are generic; I'd keep them.)
4. **Out of scope, for Needs from others:** add-project.sh prints "upload the planning chat's skill once ... build the ZIP" (singular). With four skills it should say "skills ... the ZIPs". I won't touch add-project.sh (Do not touch); I'll list it under Needs from others. Recommendation: a one-line follow-up in the next shared-lane session.

## Log
- claimed; plan written
- reply 001 received

## What changed

## What to test

## Open items

## Needs from others
