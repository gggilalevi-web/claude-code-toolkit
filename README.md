# claude-code-toolkit

אוסף כלים קטנים שבניתי סביב שיטת העבודה שלי עם Claude Code: כמה סשנים שרצים במקביל
בתוך tmux, כל אחד בענף משלו, עם ערוץ מסודר לשאלות, לאישורים ולמסירת עבודה. כל כלי
פותר בעיה אחת שנתקלתי בה בעבודה היומיומית, ואפשר להשתמש בו גם בלי לאמץ את כל השיטה.

**פעם ראשונה? מתחילים ב-[GETTING-STARTED.md](GETTING-STARTED.md).**

ההתקנה היא שני סקריפטים בשורש ה-repo. שניהם בודקים קודם מה חסר ונעצרים עם הודעה ברורה. שניהם בטוחים להרצה חוזרת, לא עורכים קובצי rc, ומקבלים `--dry-run` שמדפיס כל צעד בלי להריץ אותו. בסוף כל הרצה מודפס סיכום בשלוש קבוצות: מה הותקן עכשיו, מה כבר היה, ומה הצעד הבא.

## פתיחת פרויקט חדש: צ'קליסט

ה-toolkit משוכפל ל-`~/projects/claude-code-toolkit`, ליד הפרויקטים. במיקום אחר מחליפים את הנתיב בפקודות. אף פקודה כאן לא מתחילה ב-`cd` לסקריפט: ‏`cd` נכנס לתיקייה, והסקריפט רץ עם הנתיב שלו (או `./` מתוך התיקייה שלו).

**פעם אחת לכל שרת**

- [ ] ‏`mkdir -p ~/projects && cd ~/projects && git clone https://github.com/gggilalevi-web/claude-code-toolkit.git`
- [ ] ‏`cd ~/projects/claude-code-toolkit && ./setup-server.sh`. אם הוא מדפיס שורה ל-`~/.bashrc`, מוסיפים אותה ופותחים טרמינל חדש.
- [ ] מעלים את ה-skill לצ'אט המתכנן: [skills](skills/README.md).
- [ ] אחרי כל `git pull` של ה-toolkit מריצים שוב `./setup-server.sh`.

**לכל פרויקט חדש**

- [ ] פותחים repo ב-GitHub (ריק או עם README). לא משכפלים אותו ידנית: הסקריפט משכפל.
- [ ] בשרת: `cd ~/projects && ~/projects/claude-code-toolkit/add-project.sh <owner>/<repo>`. נוצרים `~/projects/<repo>`, ‏PR של sessions-kit, והרשמה ל-session-autostart.
- [ ] ממזגים את ה-PR (או כותבים "מאשרת" לצ'אט המתכנן).
- [ ] פעם אחת: `cd ~/projects/<repo> && git pull`, כדי ש-`start.sh` יהיה ב-checkout שממנו session-autostart מפעיל סשנים.
- [ ] פותחים צ'אט ב-claude.ai ושואלים "מה עושים היום?". מכאן הצ'אט כותב פרומפטים ומשחרר סשנים; בשרת לא צריך לעשות כלום, וכל סשן נבנה מ-`origin/main` העדכני.

## ‏`setup-server.sh`: פעם אחת לכל שרת

מתקין את מה שכל הפרויקטים בשרת חולקים: את session-autostart ואת claude-retry כשירותי systemd של המשתמש, ואת פקודת `s`. לפני כן הוא בודק שיש systemd user services, ‏git, ‏gh מחובר, ‏tmux, ‏python3, ‏curl, ‏jq ו-claude. הרצה שנייה מעדכנת: היא מריצה שוב את המתקין של כל כלי. בקובצי ה-rc הוא לא נוגע. הוא רק בודק אם `~/.bashrc` כבר טוען את `s`, ואם לא, מדפיס את השורה שצריך להוסיף.

```bash
mkdir -p ~/projects && cd ~/projects
git clone https://github.com/gggilalevi-web/claude-code-toolkit.git
cd claude-code-toolkit
./setup-server.sh --dry-run   # רק מדפיס את הצעדים
./setup-server.sh
```

## ‏`add-project.sh`: פעם אחת לכל פרויקט

מקבל נתיב ל-repo שכבר נמצא בשרת, כתובת GitHub (‏https או `git@`) או `owner/repo`. כתובת או `owner/repo` הוא משכפל לתיקייה הנוכחית, בשם ה-repo. אם התיקייה כבר קיימת והיא clone של אותו repo, הוא משתמש בה. אם יש בה משהו אחר, הוא נעצר. אחר כך הוא מתקין את sessions-kit לתוך ה-repo (ב-PR שנפתח שם, וה-checkout לא מחליף ענף) ומוסיף את ה-repo לרשימה ש-session-autostart עוקב אחריה. אם `setup-server.sh` עוד לא רץ בשרת, הוא אומר להריץ אותו קודם.

```bash
cd ~/projects
~/projects/claude-code-toolkit/add-project.sh my-org/my-repo --dry-run   # רק מדפיס את הצעדים
~/projects/claude-code-toolkit/add-project.sh my-org/my-repo
```

הצעד הבא שהוא מדפיס: למזג את ה-PR, להריץ `git pull` ב-checkout, ולפתוח צ'אט מתכנן ב-claude.ai ולשאול מה עושים היום. את ה-skill לצ'אט המתכנן מעלים פעם אחת, בנפרד: [skills](skills/README.md).

## מה בפנים

| תיקייה | מה הוא עושה | דרישות |
|---|---|---|
| [`sessions-kit`](sessions-kit/) | הבסיס. כמה סשנים של Claude Code במקביל על אותו repo, כל אחד ב-worktree ובענף משלו. ענף `plan` משמש ערוץ לפרומפטים ולתשובות, וכל סשן כותב קובץ handoff משלו. Stop hook מחכה לתשובה וממשיך את הסשן לבד, וכשהוא מפסיק להאזין הוא אומר את זה במפורש. יש פקודת `s N`, חסימות לדחיפה ל-main ולדחיפה בכוח, ו-`stats.sh` שמודד כמה זמן סשנים באמת לוקחים. ‏`add-project.sh` מתקין אותו ב-PR שנפתח ב-repo היעד | Linux, git, gh מחובר, Claude Code, ‏jq. מומלץ tmux |
| [`session-autostart`](session-autostart/) | תוספת אופציונלית ל-sessions-kit: מפעיל לבד סשן שהצ'אט המתכנן שחרר (קובץ `go/<date>/<N>` בענף `plan`), כך שאף אחד לא צריך להקליד `s N` בשרת. עוקב אחרי כמה repos לפי קובץ רשימה, מנסה כל שחרור פעם אחת בלבד, ומריץ רק את `start.sh` של ה-repo עם מספר שעבר בדיקה | Linux עם systemd user services, ‏tmux, ‏git, ‏Claude Code, ו-sessions-kit מותקן בכל repo |
| [`claude-retry`](claude-retry/) | כשסשן של Claude Code נתקע על שגיאת API חולפת (`Connection lost`, `Overloaded`, 5xx), מקליד בשבילך `try again`. בודק קודם שה-API באמת זמין, ומנסה שוב אחרי 1, 3 ו-10 דקות לפני שהוא משאיר לך את הטיפול. | Linux עם systemd user services, tmux, python3, curl. Claude Code שרץ בתוך tmux |
| [`skills`](skills/) | skill ל-claude.ai בשם `parallel-sessions`, שמלמד את הצ'אט המתכנן לנהל את הסשנים דרך sessions-kit. הפרומפטים נכתבים לענף `plan` ולא מודבקים בצ'אט. התוכנית היומית בנויה כתור, וההערכות מבוססות על הנתונים של `stats.sh`. הצ'אט עונה בעצמו על שאלות טכניות ומעביר לבעלים רק החלטות עסקיות. הוא ממזג רק אחרי אישור מפורש ועוקב ברקע אחרי סשנים שנתקעו. ‏`install.sh` אורז ZIP להעלאה | חשבון claude.ai עם skills והרצת קוד. ‏sessions-kit מותקן ב-repo. ‏python3 לאריזה |
| [`project-docs`](project-docs/) | תבניות למסמכים שהשיטה שומרת ב-repo ולא בצ'אט: ‏`prd.md` עם מילון מונחים (מונח בעברית, שם קוד אחד באנגלית), ‏`erd.md` עם תרשים Mermaid, ‏`stack.md` עם החלטות מתוארכות, ‏`milestones.md` עם בדיקות קבלה, ו-`control.md`, מסמך הבקרה החי (סטטוס, החלטות פתוחות, מה חסום). ‏`install.sh` מעתיק אותן ל-`docs/` בלי לדרוס קבצים קיימים | bash |

המתקינים של כל כלי נשארים בתיקייה שלו, לשימוש פנימי ולאפשרויות מתקדמות. הפרטים ב-README של הכלי. ‏`./test.sh` בשורש בודק את שני הסקריפטים ואת הקישורים בקובצי ה-Markdown, ולכל כלי יש `test.sh` משלו.

## רישיון

[MIT](LICENSE)
