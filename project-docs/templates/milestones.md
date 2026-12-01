# Milestones

<!--
The plan in order. Each milestone is something the owner can check by hand when it is
done. Acceptance checks are short and testable: a session's PR for that milestone is
ready when they all pass, and automated checks are preferred wherever possible.
Detail per milestone lives in its milestone PRD (project-prd skill), written shortly
before the milestone starts; its section 5 refines these checks and is the list the
acceptance run uses. Delivery = a read-only acceptance run over that list and the
security checklist, then an annotated tag on main.
Status lives in control.md, not here; this file changes only when the plan changes.
-->

## M1: <name>

- Goal: <one sentence: what the user can do after it>
- Stories: <US-001, US-002 from prd.md>
- Milestone PRD: docs/prd/M1-<slug>.md
- Depends on: <nothing | M0>
- Acceptance checks:
  - [ ] <a user with role X can ... and sees ...>
  - [ ] <a user without role X gets ...>
  - [ ] <typecheck, lint, tests and build pass>

## M2: <name>

- Goal:
- Stories:
- Milestone PRD: docs/prd/M2-<slug>.md
- Depends on: M1
- Acceptance checks:
  - [ ]
