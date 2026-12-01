# claude-code-toolkit

אוסף כלים קטנים שבניתי סביב שיטת העבודה שלי עם Claude Code: כמה סשנים שרצים במקביל
בתוך tmux, כל אחד בענף משלו, עם ערוץ מסודר לשאלות, לאישורים ולמסירת עבודה. כל כלי
פותר בעיה אחת שנתקלתי בה בעבודה היומיומית, ואפשר להשתמש בו גם בלי לאמץ את כל השיטה.

**פעם ראשונה? מתחילים ב-[GETTING-STARTED.md](GETTING-STARTED.md).**

ההתקנה היא סקריפט אחד, `add-project.sh`, שמריצים פעם אחת לכל פרויקט. הוא בודק קודם מה חסר ונעצר עם רשימה ברורה, לפני שהוא מתקין או משכפל משהו. בפעם הראשונה בשרת הוא מתקין גם את החלקים שכל הפרויקטים חולקים. הוא בטוח להרצה חוזרת, לא עורך קובצי rc, ומקבל `--dry-run` שמדפיס כל צעד בלי להריץ אותו. בסוף כל הרצה מודפס סיכום בשלוש קבוצות: מה הותקן עכשיו, מה כבר היה, ומה הצעד הבא.

## פתיחת פרויקט חדש: ארבעה צעדים

אלה אותם ארבעה צעדים שהצ'אט המתכנן נותן כשמתחילים איתו מאפס.

1. פותחים repo ב-GitHub עם README: https://github.com/new. ‏repo ציבורי פירושו שכל מה שנכנס אליו גלוי לכל אחד.
2. בשרת, שורה אחת. היא יוצרת את `~/projects` ונכנסת אליה (לשם ישוכפל הפרויקט), משכפלת את ה-toolkit אם הוא עוד לא שם, ומריצה את `add-project.sh`. מחליפים את `<owner>/<repo>` ב-repo שלכם:

   ```bash
   mkdir -p ~/projects && cd ~/projects && { [ -d claude-code-toolkit ] || git clone https://github.com/gggilalevi-web/claude-code-toolkit.git; } && ~/projects/claude-code-toolkit/add-project.sh <owner>/<repo>
   ```

   השורה עצמה צריכה רק `git`. הסקריפט בודק את שאר הדרישות ומדפיס מה חסר, מתקין בפעם הראשונה את החלקים המשותפים, משכפל את ה-repo, פותח בו PR עם sessions-kit, ורושם את ה-repo להפעלה אוטומטית של סשנים. אם הוא מדפיס שורה ל-`~/.bashrc`, מוסיפים אותה ופותחים טרמינל חדש.
3. נותנים לצ'אט המתכנן גישה לקריאה ולדחיפה ל-repo: פרויקט ב-claude.ai שה-repo מחובר אליו וה-skills פעילים בו (העלאת ה-skills, פעם אחת: [skills](skills/README.md)).
4. חוזרים לצ'אט ואומרים שזה בוצע, או מדביקים את מה שהסקריפט הדפיס אם הוא נעצר. הצ'אט בודק את ה-PR של sessions-kit, ממזג אותו אחרי מילת האישור, ומבקש להריץ `git pull` פעם אחת ב-checkout שבשרת. מכאן הצ'אט כותב פרומפטים ומשחרר סשנים, ובשרת לא צריך לעשות כלום.

## ‏`add-project.sh`

מקבל נתיב ל-repo שכבר נמצא בשרת, כתובת GitHub (‏https או `git@`) או `owner/repo`. כל הרצה עוברת על אותם שלבים:

1. **דרישות**: systemd user services, ‏git, ‏gh מחובר, ‏tmux, ‏python3, ‏curl, ‏jq ו-claude. אם משהו חסר, הוא מדפיס את כל הרשימה ונעצר לפני שהוא מתקין או משכפל משהו.
2. **החלקים המשותפים**, פעם אחת לשרת: session-autostart ו-claude-retry כשירותי systemd של המשתמש, ופקודת `s`. מה שחסר מותקן עכשיו. אם הכול כבר שם, הוא אומר את זה בשורה אחת. בקובצי ה-rc הוא לא נוגע: אם `~/.bashrc` עוד לא טוען את `s`, הוא מדפיס את השורה שצריך להוסיף.
3. **הפרויקט**: כתובת או `owner/repo` הוא משכפל לתיקייה הנוכחית, בשם ה-repo. אם התיקייה כבר קיימת והיא clone של אותו repo, הוא משתמש בה. אם יש בה משהו אחר, הוא נעצר. אחר כך הוא מתקין את sessions-kit לתוך ה-repo (ב-PR שנפתח שם, וה-checkout לא מחליף ענף) ומוסיף את ה-repo לרשימה ש-session-autostart עוקב אחריה.

```bash
cd ~/projects
~/projects/claude-code-toolkit/add-project.sh my-org/my-repo --dry-run   # רק מדפיס את הצעדים
~/projects/claude-code-toolkit/add-project.sh my-org/my-repo
```

הצעד הבא שהוא מדפיס: למזג את ה-PR של sessions-kit (או לומר לצ'אט המתכנן שזה בוצע), ואז להריץ `git pull` פעם אחת ב-checkout.

**עדכון ה-toolkit**: אחרי `git pull` בתיקיית ה-toolkit מריצים `~/projects/claude-code-toolkit/add-project.sh --update-server`. הוא מריץ שוב את המתקינים של החלקים המשותפים, בלי פרויקט.

## מה בפנים

| תיקייה | מה הוא עושה | דרישות |
|---|---|---|
| [`sessions-kit`](sessions-kit/) | הבסיס. כמה סשנים של Claude Code במקביל על אותו repo, כל אחד ב-worktree ובענף משלו. ענף `plan` משמש ערוץ לפרומפטים ולתשובות, וכל סשן כותב קובץ handoff משלו. Stop hook מחכה לתשובה וממשיך את הסשן לבד, וכשהוא מפסיק להאזין הוא אומר את זה במפורש. יש פקודת `s N`, חסימות לדחיפה ל-main ולדחיפה בכוח, ו-`stats.sh` שמודד כמה זמן סשנים באמת לוקחים. ‏`add-project.sh` מתקין אותו ב-PR שנפתח ב-repo היעד | Linux, git, gh מחובר, Claude Code, ‏jq. מומלץ tmux |
| [`session-autostart`](session-autostart/) | תוספת אופציונלית ל-sessions-kit: מפעיל לבד סשן שהצ'אט המתכנן שחרר (קובץ `go/<date>/<N>` בענף `plan`), כך שאף אחד לא צריך להקליד `s N` בשרת. עוקב אחרי כמה repos לפי קובץ רשימה, מנסה כל שחרור פעם אחת בלבד, ומריץ רק את `start.sh` של ה-repo עם מספר שעבר בדיקה | Linux עם systemd user services, ‏tmux, ‏git, ‏Claude Code, ו-sessions-kit מותקן בכל repo |
| [`claude-retry`](claude-retry/) | כשסשן של Claude Code נתקע על שגיאת API חולפת (`Connection lost`, `Overloaded`, 5xx), מקליד בשבילך `try again`. בודק קודם שה-API באמת זמין, ומנסה שוב אחרי 1, 3 ו-10 דקות לפני שהוא משאיר לך את הטיפול. | Linux עם systemd user services, tmux, python3, curl. Claude Code שרץ בתוך tmux |
| [`skills`](skills/) | ארבעה skills ל-claude.ai. ‏`parallel-sessions` מלמד את הצ'אט המתכנן לנהל את הסשנים דרך sessions-kit, ו-`stack-decision`, ‏`project-prd` ו-`data-model` כותבים את מסמכי הפרויקט (סטאק, PRD בעברית, מודל נתונים). הפרומפטים נכתבים לענף `plan` ולא מודבקים בצ'אט. התוכנית היומית בנויה כתור, וההערכות מבוססות על הנתונים של `stats.sh`. הצ'אט עונה בעצמו על שאלות טכניות ומעביר לבעלים רק החלטות עסקיות. הוא ממזג רק אחרי אישור מפורש, ועוקב אחרי סשנים שנתקעו בבדיקות שהוא מתזמן לעצמו בצ'אט. ‏`install.sh` אורז ZIP לכל skill להעלאה | חשבון claude.ai עם skills והרצת קוד. ‏sessions-kit מותקן ב-repo. ‏python3 לאריזה |
| [`project-docs`](project-docs/) | תבניות למסמכים שהשיטה שומרת ב-repo ולא בצ'אט: ‏`prd.md` עם מילון מונחים (מונח בעברית, שם קוד אחד באנגלית), ‏`erd.md` עם תרשים Mermaid, ‏`stack.md` עם החלטות מתוארכות, ‏`milestones.md` עם בדיקות קבלה, ו-`control.md`, מסמך הבקרה החי (סטטוס, החלטות פתוחות, מה חסום). ‏`install.sh` מעתיק אותן ל-`docs/` בלי לדרוס קבצים קיימים | bash |

המתקינים של כל כלי נשארים בתיקייה שלו, לשימוש פנימי ולאפשרויות מתקדמות. הפרטים ב-README של הכלי. ‏`./test.sh` בשורש בודק את `add-project.sh`, את השורה האחת (זהה ב-README, ב-GETTING-STARTED וב-skill), ואת הקישורים בקובצי ה-Markdown. לכל כלי יש `test.sh` משלו.

## רישיון

[MIT](LICENSE)
