# מתחילים

מסלול ראשון למי שכבר עובד עם Claude Code ורוצה להריץ כמה סשנים במקביל, עם צ'אט מתכנן ב-claude.ai שמנהל אותם דרך git. ההתקנה היא סקריפט אחד, `add-project.sh`, פעם אחת לכל פרויקט. בפעם הראשונה בשרת הוא מתקין גם את מה שכל הפרויקטים חולקים. את ה-skills לצ'אט המתכנן (ארבעה) מעלים בנפרד, פעם אחת. הסקריפט מסיים בסיכום: מה הותקן עכשיו, מה כבר היה, ומה הצעד הבא.

## 0. מה צריך

- שרת או מחשב Linux עם systemd user services (‏`systemctl --user` עובד)
- ‏`git`, ‏`tmux`, ‏`jq`, ‏`python3`, ‏`curl`
- ‏[`gh`](https://cli.github.com/) מחובר: `gh auth status`
- ‏Claude Code מחובר, עם Remote Control, כדי לעקוב אחרי הסשנים מ-claude.ai/code או מהאפליקציה

השורה האחת (סעיף 2) צריכה רק `git` כדי להתחיל. את כל השאר `add-project.sh` בודק לפני שהוא מתקין או משכפל משהו, ומדפיס רשימה של מה שחסר.

## 1. ה-skills לצ'אט המתכנן, פעם אחת

בונים את קובצי ה-ZIP במחשב שממנו נכנסים ל-claude.ai (צריך git ו-python3). אם ה-toolkit כבר משוכפל אצלכם, מריצים רק את `skills/install.sh` שבו.

```bash
git clone https://github.com/gggilalevi-web/claude-code-toolkit.git && claude-code-toolkit/skills/install.sh ~/Downloads   # בונה ZIP לכל skill, ארבעה
```

ב-claude.ai מעלים כל ZIP בנפרד: Customize > Skills > ‏**+** > ‏Create skill > ‏Upload a skill. צריך להפעיל קודם הרצת קוד. ‏`parallel-sessions` מנהל את הסשנים, ו-`stack-decision`, ‏`project-prd` ו-`data-model` כותבים את מסמכי הפרויקט: סטאק, PRD ומודל נתונים. הנתיב המדויק בתפריט: [skills](skills/README.md#install-upload-to-claudeai). מעלים פעם אחת, לא לכל פרויקט. מכאן אפשר פשוט לספר לצ'אט שמתחילים פרויקט חדש: הוא בודק מה כבר קיים ונותן את אותם ארבעה צעדים שבסעיף הבא.

## 2. פרויקט חדש: ארבעה צעדים

1. פותחים repo ב-GitHub עם README: https://github.com/new. ‏repo ציבורי פירושו שכל מה שנכנס אליו גלוי לכל אחד.
2. בשרת, שורה אחת. היא יוצרת את `~/projects` ונכנסת אליה (לשם ישוכפל הפרויקט), משכפלת את ה-toolkit אם הוא עוד לא שם, ומריצה את `add-project.sh`. מחליפים את `<owner>/<repo>` ב-repo שלכם:

   ```bash
   mkdir -p ~/projects && cd ~/projects && { [ -d claude-code-toolkit ] || git clone https://github.com/gggilalevi-web/claude-code-toolkit.git; } && ~/projects/claude-code-toolkit/add-project.sh <owner>/<repo>
   ```

   הסקריפט בודק את הדרישות ומדפיס מה חסר, מתקין בפעם הראשונה את החלקים המשותפים ([session-autostart](session-autostart/README.md), ‏[claude-retry](claude-retry/README.md) ופקודת `s`), משכפל את ה-repo, פותח בו PR עם [sessions-kit](sessions-kit/README.md), ורושם את ה-repo להפעלה אוטומטית של סשנים. בקובצי ה-rc הוא לא נוגע: אם הוא מדפיס שורה ל-`~/.bashrc`, מוסיפים אותה ופותחים טרמינל חדש. ‏`--dry-run` בסוף השורה: ‏`add-project.sh` רק מדפיס את הצעדים (התיקייה וה-toolkit כבר נוצרים).
3. נותנים לצ'אט המתכנן גישה לקריאה ולדחיפה ל-repo: פרויקט ב-claude.ai שה-repo מחובר אליו וה-skills פעילים בו.
4. חוזרים לצ'אט ואומרים שזה בוצע, או מדביקים את מה שהסקריפט הדפיס אם הוא נעצר. הצ'אט בודק את ה-PR של sessions-kit, ממזג אותו אחרי מילת האישור, ומבקש להריץ `git pull` פעם אחת ב-checkout שבשרת (`git -C ~/projects/<repo> pull`). מאותו רגע session-autostart מפעיל שם סשנים.

## 3. מסמכי הפרויקט

אחרי שהערוץ מותקן, הצ'אט המתכנן כותב את מסמכי הפרויקט מהתיאור שלכם, מהתבניות של [project-docs](project-docs/README.md) (PRD, ‏ERD, החלטות stack, אבני דרך, מסמך בקרה). הוא כותב אותם בענף ופותח PR, והם גרים ב-repo. להעתקה ידנית של התבניות ל-`docs/`, בלי לדרוס קבצים קיימים:

```bash
~/projects/claude-code-toolkit/project-docs/install.sh ~/projects/my-repo
```

## 4. עדכון ה-toolkit

```bash
git -C ~/projects/claude-code-toolkit pull && ~/projects/claude-code-toolkit/add-project.sh --update-server
```

‏`--update-server` מריץ שוב את המתקינים של החלקים המשותפים, בלי פרויקט.

## 5. היום הראשון

1. פותחים צ'אט חדש ב-claude.ai, בפרויקט שה-repo מחובר אליו וה-skills פעילים בו.
2. שואלים: "מה עושים היום?". הצ'אט קורא את ה-repo, בונה תור, כותב את הפרומפטים לענף `plan` ומשחרר את הסשנים.
3. session-autostart מפעיל כל סשן ששוחרר, לבד. להפעלה ידנית, בשרת, בתוך ה-repo:
   ```bash
   s 1
   ```
4. הסשן עובד בענף וב-worktree משלו. שאלות ותוכניות הוא כותב לקובץ ה-handoff שלו, והתשובות חוזרות דרך ענף `plan`. לא צריך להסתכל בטרמינל.
5. כשה-PR מוכן, הצ'אט מביא לכם אותו לאישור. עונים במילת האישור שקבעתם (למשל "מאשרת"), והצ'אט כותב לסשן `Approved, merge`.
6. הסשן ממזג, מוחק את ה-worktree שלו, וכותב בשורה האחרונה:
   ```
   Finished. You can close this window.
   ```

איך הערוץ עובד, מה עושים כשסשן מפסיק להאזין, ואיך מודדים זמנים: [`docs/sessions.md`](docs/sessions.md).
