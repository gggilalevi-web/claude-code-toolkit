# project-docs

Templates for the documents a project keeps in its repo instead of in a chat: what is built, the data model, the stack decisions, the milestones and where things stand now. Claude Code sessions and the planning chat both read them from the repo, so a decision made once stays made, and a new chat picks up from the files instead of an old conversation.

## The documents

| File in `docs/` | What it holds | Changes when |
| :- | :- | :- |
| [`prd.md`](templates/prd.md) | the product requirements, in Hebrew: glossary, overview, goals, users and access, user stories (US-001, ...) with acceptance criteria, business rules (BR-), functional requirements (FR-), privacy, out of scope, success criteria, open questions. Milestone PRDs go in `docs/prd/M<n>-<slug>.md` | the scope changes |
| [`erd.md`](templates/erd.md) | the data model: a Mermaid ER diagram, tables with types and sources, relationships, derived values, value sets, access (RLS and roles), indexes, and a coverage map of every story and rule | the schema changes (here first, then migrations) |
| [`stack.md`](templates/stack.md) | the stack decision: summary, assumptions, the stack (environments by variable name only), why, alternatives, risks, versions, the final decision, and a dated change table where a change is a new row that replaces an old one | a decision is made or replaced |
| [`milestones.md`](templates/milestones.md) | the plan in order, each milestone with its stories, its milestone PRD and acceptance checks the owner can verify | the plan changes |
| [`control.md`](templates/control.md) | the living control document: status per milestone, open decisions, what's blocked, temporary wrappers, what's next | after every merge |

The planning chat writes `stack.md`, `prd.md` and `erd.md` with the claude.ai skills in [`skills/`](../skills/) (stack-decision, project-prd, data-model), in that order, and `milestones.md` and `control.md` from these templates. Each template follows the sections its skill produces. `prd.md` is the project-prd skill's general PRD template, word for word (`skills/test.sh` checks it); its guidance lines are plain Hebrew text that the writer replaces with real content. The other templates have short guidance in HTML comments (`<!-- ... -->`), which GitHub doesn't render; keep them or delete them as you fill the file in.

The glossary in `prd.md` (section 1) is the one place a term gets its code name. With a product described in Hebrew, it keeps a single English name for each thing across code, schema, UI keys and prompts.

## Install

```bash
./install.sh <path-to-repo>            # copies the templates into <repo>/docs/
./install.sh <path-to-repo> --dry-run  # only shows what it would add
```

It never overwrites: a file that already exists in `docs/` is kept and reported as `kept`, the rest are `added`. Running it again adds only what's missing. It commits nothing; commit the new files on a branch like any other change. It sits next to [sessions-kit](../sessions-kit/)'s `docs/sessions.md` without touching it, and works without the kit too.

## Tests

```bash
./test.sh
```

Offline. It checks that `install.sh` adds every template, keeps existing files (and symlinks) untouched, adds nothing on a second run, changes nothing with `--dry-run` and refuses bad arguments, and that the templates have their titles, the Hebrew glossary section and table, the Mermaid diagram and the sections of the data-model and stack-decision skills, with no personal paths, emails or session URLs.
