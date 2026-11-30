# מתחילים

מסלול ראשון למי שכבר עובד עם Claude Code ורוצה להריץ כמה סשנים במקביל, עם צ'אט מתכנן ב-claude.ai שמנהל אותם דרך git. ההתקנה היא שני סקריפטים: `setup-server.sh` פעם אחת לשרת, ו-`add-project.sh` פעם אחת לכל פרויקט. את ה-skill לצ'אט המתכנן מעלים בנפרד. כל סקריפט מסיים בסיכום: מה הותקן עכשיו, מה כבר היה, ומה הצעד הבא.

## 0. מה צריך

- שרת או מחשב Linux עם systemd user services (‏`systemctl --user` עובד)
- ‏`git`, ‏`tmux`, ‏`jq`, ‏`python3`, ‏`curl`
- ‏[`gh`](https://cli.github.com/) מחובר: `gh auth status`
- ‏Claude Code מחובר, עם Remote Control, כדי לעקוב אחרי הסשנים מ-claude.ai/code או מהאפליקציה
- repo ב-GitHub שאתם עובדים עליו

`setup-server.sh` בודק את כל אלה לפני שהוא מתקין משהו, ומדפיס רשימה של מה שחסר.

## 1. השרת: `setup-server.sh`

```bash
mkdir -p ~/projects && cd ~/projects
git clone https://github.com/gggilalevi-web/claude-code-toolkit.git
cd claude-code-toolkit
./setup-server.sh --dry-run   # רק מדפיס את הצעדים
./setup-server.sh
```

הוא מתקין את [session-autostart](session-autostart/README.md) (מפעיל לבד סשן שהצ'אט שחרר, בלי להקליד `s N`), את [claude-retry](claude-retry/README.md) (כשסשן נתקע על שגיאת API חולפת, מקליד בשבילכם `try again`), ואת פקודת `s`. בקובצי ה-rc הוא לא נוגע: אם `~/.bashrc` עוד לא טוען את `s`, הוא מדפיס שורה אחת. מוסיפים אותה ופותחים טרמינל חדש. אחרי עדכון של ה-toolkit (`git pull`) מריצים אותו שוב.

## 2. כל פרויקט: `add-project.sh`

```bash
cd ~/projects                                                 # לכאן ישוכפל ה-repo
~/projects/claude-code-toolkit/add-project.sh my-org/my-repo --dry-run   # רק מדפיס את הצעדים
~/projects/claude-code-toolkit/add-project.sh my-org/my-repo
```

במקום `owner/repo` אפשר לתת כתובת GitHub, או נתיב ל-checkout שכבר קיים בשרת. הסקריפט מתקין את [sessions-kit](sessions-kit/README.md) לתוך ה-repo ופותח שם PR (ה-checkout עצמו לא מחליף ענף), ומוסיף את ה-repo לרשימה של session-autostart. ממזגים את ה-PR שהוא מדפיס ומריצים `git pull` ב-checkout. מאותו רגע session-autostart מפעיל שם סשנים.

## 3. ה-skill לצ'אט המתכנן

```bash
skills/install.sh ~/Downloads   # בונה parallel-sessions.zip
```

ב-claude.ai מעלים את ה-ZIP: Customize > Skills > ‏**+** > ‏Create skill > ‏Upload a skill. צריך להפעיל קודם הרצת קוד, והצ'אט צריך גישה לקריאה ולדחיפה ל-repo. הנתיב המדויק בתפריט: [skills](skills/README.md#install-upload-to-claudeai). מעלים פעם אחת, לא לכל פרויקט. הצ'אט המתכנן מפעיל את הסשנים בעצמו: כותב סימון `go/<date>/<N>` בענף `plan` ובודק שהסשן התחיל. אומרים לו פעם אחת שה-repo במעקב של session-autostart.

## 4. אופציונלי: מסמכי הפרויקט

‏[project-docs](project-docs/README.md): תבניות למסמכי הפרויקט שגרים ב-repo (PRD, ‏ERD, החלטות stack, אבני דרך, מסמך בקרה). מעתיק ל-`docs/` בלי לדרוס קבצים קיימים:

```bash
~/projects/claude-code-toolkit/project-docs/install.sh ~/projects/my-repo
```

## 5. היום הראשון

1. פותחים צ'אט חדש ב-claude.ai, בפרויקט שה-repo מחובר אליו וה-skill פעיל בו.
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
