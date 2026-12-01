---
name: project-prd
description: Use when writing or revising a PRD for a project that Claude Code sessions will build from: the general PRD or a per-milestone PRD.
---

# Project PRD

The PRD is written in the planning chat with the owner and used by Claude Code to build. It defines WHAT the product does; stack, schema and APIs live in their own documents (see the stack-decision and data-model skills) and never in the PRD. Output: `docs/prd.md` (the project-docs template), plus one file per milestone.

## 0. Language
- **The PRD is written in the owner's language**, so the owner can review it easily and the UI wording appears exactly as it will be shown. The examples below are in Hebrew, the author's language; use the owner's.
- **Stays in English:** IDs (US-001, BR-3, FR-2), file paths, and the code names in the glossary. Technical product names stay as they are.
- **The glossary is mandatory** (section 5, §1 of the template). Every domain term used in the PRD has exactly one code name there; Claude Code uses only those names for tables, columns, enums, routes and variables. A new domain term is added to the glossary in the same edit that introduces it.
- Text that appears in the UI is written exactly as it should appear and wrapped in quotes.
- Prompts to Claude Code that point to the PRD are still written in English ("Build US-004 per docs/prd.md").

## 1. Inputs - start from the agreed spec, not from an idea
Before asking anything, read what already exists: the spec or brief that was agreed (with a client: the one that was priced), any agreement, the project's decisions or control document, and the repo (pull the latest). A PRD translates an agreed scope into buildable, testable requirements. It never expands that scope.

## 2. Two document types
- **General PRD** (`docs/prd.md`): the whole agreed system, including the glossary.
- **Milestone PRD** (`docs/prd/M<n>-<slug>.md`): one per milestone, referencing user stories from the general PRD by ID and using only glossary terms.
Write the general PRD first. Write each milestone PRD shortly before that milestone starts.

## 3. Process
1. **Read** the inputs silently. Extract features, users, rules, exclusions and domain terms; map each to its source in the spec.
2. **Clarify only real gaps.** Ask only what the spec and decisions doc don't answer. Use lettered options (a/b/c/d: other), batch the questions in one message, and mark which ones the owner can answer and which need their client, if there is one. A follow-up is allowed when an answer opens a real gap. Anything still unresolved goes to Open Questions; never fill a gap by inventing.
3. **Draft** the full document in one pass, using the template below, then run the quality checks.
4. **Review.** Ask what needs to change (section + what). Apply the requested changes. If a requested change creates a problem (scope creep, contradiction with the spec, a privacy issue), say so directly before applying it.
5. **Deliver** the final document as a .md file. It reaches the repo through a branch and a PR (the planning chat's own, or a session's), never by the owner copying text by hand.

## 4. Scope discipline
- Do not add features nobody asked for. If something looks missing, raise it as a question, not as a requirement.
- Every user story names its source: spec section (`אפיון §4.2`) or `החלטה <date>`. A story with no source is either removed or marked as an addition that needs the owner's decision (with a client: it needs pricing) and flagged to the owner.
- Items that were specced but not agreed (with a client: not priced) go in Out of Scope, explicitly, with the reason.
- If a requirement exceeds the agreed spec, flag it as a change request (with a client it has a pricing implication) instead of writing it in.
- If a technical question comes up, note it for the stack/schema stage in one line and return to the PRD.

## 5. General PRD template

```markdown
# PRD: <שם הפרויקט>
גרסה <n> - <תאריך> - מסמכי מקור: <אפיון, הסכם, מסמך החלטות>

## 1. מילון מונחים
| מונח | שם בקוד | משמעות |
|---|---|---|
| לקוח | `client` | בעל עסק שמשלם על פרסום |
| הקפאה | `freeze` | ... |
Status and type values get their code value too: פעיל = `active`.

## 2. סקירה
2-3 sentences: what the system is, what problem it solves, who uses it. No marketing words.

## 3. מטרות
3-6 bullets, each specific and verifiable ("the manager sees every client with an open debt on one screen", not "better debt management").

## 4. משתמשים והרשאות
Each user type (including automations acting on the system): what they do, what they may see and change, and what they must NOT see.

## 5. סיפורי משתמש
### US-001: <כותרת קצרה>
**מקור:** אפיון §x.y | החלטה <תאריך>
**סיפור:** בתור <משתמש>, אני רוצה <פעולה> כדי ש<תוצאה>.
**קריטריוני קבלה:**
- [ ] Observable, testable criterion
(3-6 criteria per story.)

## 6. כללי עסק
Numbered rules the system enforces regardless of screen: timings, conditions, calculations, status definitions, calendar rules.
- BR-1: כאשר <תנאי>, המערכת <תוצאה נצפית>.

## 7. דרישות פונקציונליות
System-level behaviors not already covered by stories or rules (notifications, scheduled jobs, integrations as seen by the user, error handling).
- FR-1: ...

## 8. פרטיות וטיפול במידע
Product-level only: which personal data is collected and why it is needed, who sees it, how long it is kept, what the client can export or delete, what never appears in messages or notifications.

## 9. מחוץ להיקף
Mandatory, at least 3 items. Include specced-but-not-priced items and features deliberately deferred to a later paid phase, each with one line of reason.

## 10. קריטריוני הצלחה
Up to 5 signals the delivered system does its job (not business KPIs).

## 11. שאלות פתוחות
Split into questions for the owner and questions for their client, if there is one. If none: "אין כרגע."
```

## 6. Milestone PRD template

```markdown
# M<n>: <שם אבן הדרך>
חלק מ-PRD גרסה <n> - מועד <תאריך> (count only the owner's working days)

## 1. מטרה
One or two sentences: what exists at the end of this milestone that didn't before.

## 2. סיפורים כלולים
US-IDs from the general PRD, with any milestone-specific narrowing of their criteria.

## 3. תלויות
Previous milestones, client inputs, third parties, access or accounts that must exist first.

## 4. הגדרת "הושלם"
What the owner can demonstrate or hand over; what "delivered" means here (to testing, not go-live, unless stated).

## 5. רשימת קבלה
Testable items, including the security checklist items that apply (RLS, auth on new routes, no personal data in logs).

## 6. לא באבן דרך זו
What a reader might expect here but belongs to a later milestone or is out of scope.

## 7. שאלות פתוחות
```

## 7. Writing rules
- Acceptance criteria describe what a tester sees: "כששומרים עם שדה טלפון ריק, מופיעה הודעת שגיאה מתחת לשדה." Not "הטופס מאמת קלט".
- Banned: "וכו'", "וכן הלאה", "עובד כראוי", "מטפל ב", "מנהל", "תומך ב", "מעבד" unless the observable behavior follows.
- Use only glossary terms for domain concepts; never two words for the same thing.
- Never mention databases, tables, fields, frameworks, libraries, endpoints, or infrastructure (glossary code names are naming conventions, not design).
- IDs (US-, BR-, FR-) are stable: never renumber; retire an ID with "(הוסר <תאריך>: סיבה)".
- Short and exact beats long and vague.

## 8. Quality checks (silently, before showing any draft)
- Every domain term in the document appears in the glossary, with one code name; no term has two Hebrew names or two code names.
- Every story has a source and 3-6 observable criteria.
- Nothing exceeds the agreed spec without the needs-a-decision flag.
- Out of Scope has at least 3 items and includes specced-but-unpriced items.
- Users-and-access and privacy sections are filled, not boilerplate.
- No technical implementation language.
- Every milestone PRD story ID exists in the general PRD.