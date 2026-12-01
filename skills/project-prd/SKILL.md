---
name: project-prd
description: "Use when writing or revising a PRD for a project that Claude Code sessions will build from: the general PRD or a per-milestone PRD."
---

# Project PRD

The PRD is written in the planning chat with the owner and used by Claude Code to build. It defines WHAT the product does; stack, schema and APIs live in their own documents (the stack-decision and data-model skills write them: `docs/stack.md`, `docs/erd.md`) and never in the PRD. Output: `docs/prd.md` (the project-docs template), plus one file per milestone (`docs/prd/M<n>-<slug>.md`). The milestone order itself lives in `docs/milestones.md`, and where things stand in `docs/control.md`.

## 0. Language
- **The whole PRD is written in Hebrew**: titles, section headings, stories, rules, criteria, notes and open questions. No English prose anywhere in the document. Why: the owner reviews it line by line, and the UI wording appears exactly as it will be shown. The templates below are the wording to use.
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
| לקוח | `client` | מי שמזמין שירות מהעסק |
| הקפאה | `freeze` | ... |

גם ערכי סטטוס וסוג מקבלים שם בקוד: פעיל = `active`.

## 2. סקירה
שניים-שלושה משפטים: מהי המערכת, איזו בעיה היא פותרת, מי משתמש בה. בלי מילות שיווק.

## 3. מטרות
שלוש עד שש מטרות, כל אחת מדויקת וניתנת לבדיקה ("המנהלת רואה במסך אחד את כל הלקוחות עם חוב פתוח", ולא "ניהול חובות טוב יותר").

## 4. משתמשים והרשאות
לכל סוג משתמש (כולל אוטומציות שפועלות על המערכת): מה הוא עושה, מה מותר לו לראות ולשנות, ומה אסור לו לראות.

## 5. סיפורי משתמש
### US-001: <כותרת קצרה>
**מקור:** אפיון §x.y | החלטה <תאריך>
**סיפור:** בתור <משתמש>, אני רוצה <פעולה> כדי ש<תוצאה>.
**קריטריוני קבלה:**
- [ ] קריטריון שאפשר לראות ולבדוק

(שלושה עד שישה קריטריונים לכל סיפור.)

## 6. כללי עסק
כללים ממוספרים שהמערכת אוכפת בכל מסך: תזמונים, תנאים, חישובים, הגדרות סטטוס, כללי לוח שנה.
- BR-1: כאשר <תנאי>, המערכת <תוצאה נצפית>.

## 7. דרישות פונקציונליות
התנהגויות ברמת המערכת שלא כוסו בסיפורים או בכללים: התראות, משימות מתוזמנות, חיבורים למערכות אחרות כפי שהמשתמש רואה אותם, טיפול בשגיאות.
- FR-1: ...

## 8. פרטיות וטיפול במידע
ברמת המוצר בלבד: איזה מידע אישי נאסף ולמה הוא נחוץ, מי רואה אותו, כמה זמן הוא נשמר, מה הלקוח יכול לייצא או למחוק, ומה לעולם לא מופיע בהודעות ובהתראות.

## 9. מחוץ להיקף
חובה, לפחות שלושה פריטים. כולל פריטים שאופיינו ולא סוכמו (מול לקוח: לא תומחרו) ופיצ'רים שנדחו בכוונה לשלב מאוחר, כל אחד עם שורת נימוק.

## 10. קריטריוני הצלחה
עד חמישה סימנים לכך שהמערכת שנמסרה עושה את עבודתה (לא מדדים עסקיים).

## 11. שאלות פתוחות
בחלוקה: שאלות לבעלת הפרויקט, ושאלות ללקוח שלה אם יש. אם אין שאלות: "אין כרגע."
```

## 6. Milestone PRD template

```markdown
# M<n>: <שם אבן הדרך>
חלק מ-PRD גרסה <n> - מועד <תאריך> (סופרים רק את ימי העבודה של בעלת הפרויקט)

## 1. מטרה
משפט או שניים: מה קיים בסוף אבן הדרך הזאת ולא היה קיים לפניה.

## 2. סיפורים כלולים
מזהי הסיפורים (US) מה-PRD הכללי, עם צמצום של הקריטריונים אם יש כזה באבן הדרך הזאת.

## 3. תלויות
אבני דרך קודמות, חומרים מהלקוח, צד שלישי, גישות וחשבונות שחייבים להתקיים קודם.

## 4. הגדרת "הושלם"
מה בעלת הפרויקט יכולה להדגים או למסור, ומה פירוש "נמסר" כאן (לבדיקות, לא לעלייה לאוויר, אלא אם נכתב אחרת).

## 5. רשימת קבלה
פריטים שאפשר לבדוק, כולל סעיפי האבטחה שחלים: הרשאות גישה לנתונים, הזדהות בכל נתיב חדש, בלי מידע אישי בלוגים.

## 6. לא באבן דרך זו
מה שקוראת עשויה לצפות למצוא כאן, אבל שייך לאבן דרך מאוחרת או נמצא מחוץ להיקף.

## 7. שאלות פתוחות
```

The guidance lines inside both templates are instructions to the writer: in the finished PRD each is replaced by real content, in Hebrew.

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
- Out of Scope has at least 3 items and includes specced-but-not-agreed items (with a client: unpriced).
- Users-and-access and privacy sections are filled, not boilerplate.
- No technical implementation language.
- No English prose: outside IDs, code names, file paths and product names, every word in the document is Hebrew.
- Every milestone PRD story ID exists in the general PRD.