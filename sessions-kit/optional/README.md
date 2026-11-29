# Optional, stack-specific parts

**None of this is installed by `install.sh`.** Each part fits a particular stack. Copy what you use by hand.

## `settings-node.json`: Node / npm / TypeScript

Allow rules so sessions run the usual Node checks without prompts, plus WebFetch for common docs sites. Merge the `allow` entries into `.claude/settings.json` → `permissions.allow`.

`start.sh` already runs `npm install` in a new worktree when the repo has a `package.json`, and `npx next typegen` when it depends on `next`. Nothing to configure for that.

## `settings-db-docker.json`: local database and Docker guardrails

Deny rules for a shared local database and for Docker, for when the developer runs the infrastructure by hand. Written for the Supabase CLI. Adapt the commands to your database tool. Merge the `deny` entries into `permissions.deny`. Local `db reset` is allowed for a DB-lane session only. Remove those two allow entries before real data lives on the machine.

## `vercel.json`: deploy main only

With Vercel's Git integration, every pushed branch gets a preview deploy. With many session branches, that can hit a plan's daily deploy limit. This file turns deploys off for every branch except `main`. Put it at the repo root, or merge its `git` key into your existing `vercel.json`. Change `main` if your default branch has another name. Sessions then check their work locally (build, tests, headless browser) and production deploys once per merge.

## Model

The core settings don't pin a model. To run every session on a specific model, add it to `.claude/settings.json`:

```json
"model": "opus"
```

The `fable-reviewer` subagent pins `model: fable` in `.claude/agents/fable-reviewer.md`. Without access to that model, change the line to `model: inherit` or another model you have.
