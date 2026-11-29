# PRD: <project name>

<!--
The product requirements: what is built, for whom, and why. Claude Code sessions build
from this file, so keep it in the repo and change it here, never only in a chat.
Write it in the language you think in; Hebrew is fine. Code, tables, columns, routes and
files use the English code names from the glossary below, one name per term, everywhere.
Per-milestone detail can live in a section per milestone or in prd-<milestone>.md.
-->

- Owner: <name or role>
- Last updated: <YYYY-MM-DD>

## Problem

<!-- Who has the problem, what it costs them today, in two or three sentences. -->

## Users and roles

<!-- One line per role: who they are and what they need to do. These roles drive access control. -->

| Role | Code name | What they do |
| :- | :- | :- |
| <role> | `<role_code>` | <one line> |

## Glossary

<!--
One English code name per domain term. Sessions use exactly this name in code, the schema
(erd.md) and the UI keys, so the same thing is never called two names. Add a row before a
new term appears in code; rename only here first.
-->

| Hebrew term | Code name | Meaning |
| :- | :- | :- |
| לקוח | `customer` | <what it means in this project> |
| הזמנה | `order` | <...> |

## Scope

### In

<!-- Features as short, testable statements. Number them (F1, F2, ...) so milestones and prompts can refer to them. -->

- F1: <the user can ...>

### Out

<!-- What this project explicitly does not do, at least for now. Saves arguments later. -->

## Flows

<!-- The main user flows, step by step. One subsection per flow. -->

## Data

<!-- The entities and what must be kept about them. The schema itself lives in erd.md. -->

## Integrations

<!-- External systems, what goes in and out, who owns the credentials (never the keys themselves). -->

## Non-functional

<!-- Privacy and personal data, permissions, performance, languages and RTL, accessibility, backups. -->

## Open questions

<!-- Move each one to control.md "Open decisions" once someone has to decide it. -->
