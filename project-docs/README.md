# project-docs

Templates for the documents a project keeps in its repo instead of in a chat: what is built, the data model, the stack decisions, the milestones and where things stand now. Claude Code sessions and the planning chat both read them from the repo, so a decision made once stays made, and a new chat picks up from the files instead of an old conversation.

## The documents

| File in `docs/` | What it holds | Changes when |
| :- | :- | :- |
| [`prd.md`](templates/prd.md) | the product requirements: problem, roles, features (F1, F2, ...), flows, and a glossary that maps each domain term (e.g. Hebrew) to one English code name | the scope changes |
| [`erd.md`](templates/erd.md) | the data model as a Mermaid ER diagram, plus who may read and write each entity | the schema changes (here first, then migrations) |
| [`stack.md`](templates/stack.md) | technology decisions, one dated row each with its reason; a change is a new row that replaces an old one | a decision is made or replaced |
| [`milestones.md`](templates/milestones.md) | the plan in order, each milestone with acceptance checks the owner can verify | the plan changes |
| [`control.md`](templates/control.md) | the living control document: status per milestone, open decisions, what's blocked, what's next | after every merge |

Each template has short guidance in HTML comments (`<!-- ... -->`), which GitHub doesn't render. Keep them or delete them as you fill the file in.

The glossary in `prd.md` is the one place a term gets its code name. With a product described in Hebrew, it keeps a single English name for each thing across code, schema, UI keys and prompts.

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

Offline. It checks that `install.sh` adds every template, keeps existing files (and symlinks) untouched, adds nothing on a second run, changes nothing with `--dry-run` and refuses bad arguments, and that the templates have their titles, the glossary table and the Mermaid diagram, with no personal paths, emails or session URLs.
