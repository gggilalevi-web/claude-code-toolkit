# Session: skills-sessions-method
- Lane: Feature (skills/ only)
- Branch: s/skills-sessions-method
- Allowed scope: skills/**, the root README.md row for skills
- IDs: skills
- Status: waiting
<!-- Status values: in progress | waiting | done | blocked. "waiting" = questions below, reply comes via the plan branch. -->

## Waiting for
1. PR #3 ready: https://github.com/gggilalevi-web/claude-code-toolkit/pull/3. Merge? Recommendation: yes (skills/test.sh passes; scope is skills/ and the README row only).

## Log
- claimed
- skill, README, install.sh, test.sh pushed; origin/main merged (no changes)
- PR #3 opened, merge approval requested

## What changed
- `skills/parallel-sessions/SKILL.md`: generic claude.ai skill for the planning/coordinator chat. The 15 rules from the prompt, each with its reason. It points to `docs/sessions.md` and the CLAUDE.md Working method instead of repeating them. No names of people, clients, repos or servers. The approval word and the playbook marker appear only as "the author uses ...".
- `skills/README.md` (English): what the skill is, that it assumes sessions-kit, how to upload it. The upload path was checked against Anthropic's Help Center on 2026-11-29: Customize > Skills > + > Create skill > Upload a skill. Code execution must be on (Settings > Capabilities). The README says the path has moved before and to check the linked pages first.
- `skills/install.sh`: runs test.sh, then packages `<name>.zip` with the skill folder at its root (python3 zipfile; `zip` isn't installed here). `*.zip` is git-ignored in `skills/`.
- `skills/test.sh`: checks frontmatter (name lowercase-hyphen, <= 64 characters and the same as the folder; description <= 200 characters, the claude.ai limit; only known keys), that relative links resolve in every .md, the scrub (personal paths, emails, session URLs) and the ZIP layout. A deliberately broken copy fails all four checks.
- Root README: the skills row changed from "coming soon" to the real description (Hebrew).

## What to test
- Upload `parallel-sessions.zip` (from `skills/install.sh`) to claude.ai and check that it is accepted and triggers in a new chat ("what do we do today?"). A session can't do this because it needs the owner's claude.ai account.

## Open items
1. Deviation: the prompt asked for SKILL.md and README only. I also added `install.sh` and `test.sh` because CLAUDE.md requires them for every tool folder. install.sh only packages the ZIP; the upload itself is manual.
2. The skill doesn't link to the toolkit's GitHub URL, because the URL contains the owner's handle and the prompt asked for no names. It says "sessions-kit, which must be installed in the repo". skills/README.md links to it with a relative path.
3. Commit author name on this branch is the global git `user.name`, not the handle used on main; the email is the noreply address, so it is fine for squash-merge. Recommendation: none needed; optionally set a repo-local `user.name` later.
4. The author's private skill has more detail that I left out because it is stack-specific (DB lane, migrations, design foundation, releases). Recommendation: keep this skill generic; add those as separate skills if wanted.

## Needs from others
- none
