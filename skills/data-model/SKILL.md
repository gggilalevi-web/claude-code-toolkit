---
name: data-model
description: "Use when designing or revising a project's data model from its PRD: a Postgres schema document with a Mermaid ER diagram (default), or a logical ERD when the stack isn't Postgres."
---

# Data model

Input: the approved PRD (the project-prd skill). Output: `docs/erd.md` (the project-docs template), which Claude Code turns into migrations. Written in English; discussion with the owner in their language.

## 1. Which path
- **Default - the stack is Postgres:** go straight to a physical schema with real Postgres types, constraints and RLS. No separate logical ERD.
- **Alternative - the stack is not Postgres, or not decided yet:** produce a logical ERD (section 9), then hand it to the stack decision (the stack-decision skill); the physical model is done after the stack is chosen.

## 2. Process
1. **Read** the PRD silently: the glossary, user stories with IDs, business rules, users-and-access, privacy section, Out of Scope (a contract: nothing out of scope gets a table).
2. **Clarify only real ambiguities** (0-4 questions, lettered options), using the patterns in section 6. Don't ask about standard fields or anything the PRD already implies.
3. **Draft** the whole document in one pass with the template in section 4; run the quality checks in section 8.
4. **Review** with the owner; apply requested changes and flag any that break a principle (redundancy, missing RLS, out-of-scope tables).
5. **Deliver** the final document; it reaches the repo through a PR, and a DB-lane session writes migrations from it, with a separate read-only review of the migrations before merge.

## 3. Modeling principles (always)
- **Names come from the PRD glossary.** Table, column and value names use the glossary's code names (pluralized for tables). A concept missing from the glossary is added to the PRD glossary first, not invented here.
- **No redundancy.** No column that duplicates something derivable; derive it in a view or generated column.
- **Computed, not stored, statuses** where the status follows from other data.
- **Configurable behavior lives in data.** Timings, triggers, channels and similar values someone may want to change later are rows in the DB, locked only in the UI.
- **Flexible where the project will grow**, without building what nobody asked for.
- **Exact numbers.** Money and billing/usage units are `numeric`, never `real`/`float`.
- **One source of truth per field.** Note which system owns each externally-sourced field.
- **Personal data is minimal and marked.** Every column holding personal data is flagged `PII` in Notes.
- **Access is part of the model.** RLS on every table, default deny, explicit policies; automations get a restricted role with only the tables and operations they need.

## 4. Document template (docs/erd.md)

```markdown
# ERD: <Project>
Version <n> - <date> - Based on PRD v<n>

## 1. Overview
2-3 sentences: the core things the system tracks and the shape of the data.

## 2. Diagram
(mermaid erDiagram)

## 3. Tables
### <table_name>
**Purpose:** one sentence. **Glossary:** <the term in the PRD's language>
**Source:** US-001, BR-3 (or "System: <justification>")
| Column | Type | Null | Default | Constraints | Notes |
|---|---|---|---|---|---|
| id | uuid | no | gen_random_uuid() | PK | |
| ... | | | | | PII / owner system / meaning |
| created_at | timestamptz | no | now() | | |
| updated_at | timestamptz | no | now() | | trigger |

## 4. Relationships
**a -> b:** one-to-many. Meaning in one sentence. On delete: cascade / restrict / set null (and why). Source: US-xxx.

## 5. Derived values
Each computed status or total: the definition, and whether it is a view, generated column or query.

## 6. Value sets
For each status/type list: the allowed values (glossary code values) and how they are enforced (check constraint, lookup table, or Postgres enum) with the reason.

## 7. Access (RLS and roles)
Per table: who can select / insert / update / delete, and the policy logic in words. List DB roles (app user, automation role, admin) and their grants.

## 8. Indexes
Only for foreign keys used in joins, unique business keys, and query paths the PRD clearly needs.

## 9. Coverage map
| Story / rule | Tables |
Every US- and BR- ID from the PRD. Flag with ⚠️ any story with no table (UI-only, or a possible PRD gap).

## 10. Decisions
Dated one-line decisions made while modeling.

## 11. Open questions
```

## 5. Postgres type defaults
| Need | Use | Avoid / note |
|---|---|---|
| Primary key | `uuid default gen_random_uuid()` | serial IDs exposed in URLs |
| Date + time | `timestamptz` | `timestamp` without zone (daylight saving: every scheduled reminder depends on it) |
| Calendar date only | `date` | |
| Money, rates, billing units | `numeric` (precision when known) | `real`, `float`, `integer` for fractional values |
| Counts | `integer` | |
| Text | `text` (+ `check (char_length(...) <= n)` when a limit matters) | `varchar(n)` |
| Phone | `text`, normalized (E.164), `unique` when it identifies a person | storing formatting variants |
| Email | `text`, lowercased, `unique` when it's a login/identity | |
| Yes/no | `boolean not null default ...` | nullable booleans without a meaning for null |
| Fixed value list that may change | lookup table or `text` + `check` | Postgres `enum` (adding a value needs a migration) |
| Truly fixed value list | Postgres `enum` acceptable | |
| Genuinely flexible data | `jsonb` | using jsonb to avoid modeling |
| Files | object storage in a private bucket; store the object path, not a public URL | |

Standard columns: `id`, `created_at`, `updated_at` (with an update trigger). Add `deleted_at` only when the PRD needs restore/trash; add audit columns (`created_by`, history tables) only when the PRD needs them.

Naming: tables plural snake_case (`clients`), columns snake_case, foreign keys `<entity>_id`, booleans `is_/has_`, timestamps `<verb>_at`.

## 6. Modeling patterns - ask when ambiguous
- **State vs separate entity.** Same record moving through stages with mostly the same fields -> one table with a status. Different fields, lifecycle or audience -> separate tables.
- **Many-to-many.** Pure link -> plain join table. The relationship has its own data (role, date, price, period) -> a named join table with those columns. In Postgres every M:N needs a join table; the question is only whether it carries attributes.
- **Sharing / visibility.** Token link -> token column. Visible to all users -> boolean. Specific people -> join table (with role if needed). Invitation flow -> separate invitations table.
- **One child, several possible parents** (e.g. notes on a client or a property). Prefer multiple nullable foreign keys plus a `check` that exactly one is set: it keeps referential integrity. A `type + id` pair only when parents are many and integrity matters less.
- **Deleting.** Default hard delete. Soft delete only for trash/restore/retention needs. Archiving as a user action -> a status value.
- **History.** None by default. Snapshot table for "see previous versions"; field-level audit table for "who changed what".
- **Files.** One file per row -> path column. Many files or files with their own lifecycle -> files table.
- **Tenancy.** Single organization per project by default: no tenant column. Only model tenants when the PRD has organizations/workspaces that own data.
- **Time groupings** (monthly summaries, reports). Computed on demand -> view. Stored, edited or locked -> table.
- **When unsure, choose the simpler model** and record it under Open Questions: adding a table later is cheap, removing one after code depends on it is not.

## 7. Mermaid erDiagram essentials
- Starts with `erDiagram`. Relationship line: `CLIENTS ||--o{ PROPERTIES : "owns"`.
- Cardinality: `||` exactly one, `|o` zero or one, `}o` zero or many, `}|` one or many. Left side belongs to the left entity.
- Use specific verb labels in quotes ("owns", "books", "paid for"), never "has".
- Entity block: `CLIENTS { uuid id PK  text full_name  uuid region_id FK }`, one column per line. Keep table names identical in relationships and blocks. Comments in quotes after the column.
- For large models, show all tables and keys in the diagram and leave full column lists to section 3.

## 8. Quality checks (silently, before showing)
- Every table and value name matches the PRD glossary.
- Every table has a Source; nothing out of scope has a table.
- Every US-/BR- ID appears in the coverage map.
- No derivable value is stored; derived values are listed in section 5.
- Money and units are numeric; all timestamps are timestamptz.
- Every relationship states on-delete behavior.
- Every table has RLS policies described; automation role grants are explicit.
- PII columns are flagged; no column collects data the PRD doesn't need.
- Mermaid is valid and consistent with section 3.

## 9. Alternative path: logical ERD (stack not Postgres or undecided)
Same process, the same file (`docs/erd.md`) and the same sections 1, 2, 3, 4, 5, 9, 11, but database-agnostic:
- Types only: `string`, `text`, `integer`, `decimal`, `boolean`, `date`, `datetime`, `enum: [..]`, `reference: <Entity>`, `json`.
- No physical types, indexes or RLS; access is described in words per entity.
- Entities PascalCase singular, named from the glossary. End with: "Logical model ready for the stack decision." After the stack is chosen, convert it to the physical schema of that stack.