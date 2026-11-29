# מתחילים

מסלול ראשון למי שכבר עובד עם Claude Code ורוצה להריץ כמה סשנים במקביל, עם צ'אט מתכנן ב-claude.ai שמנהל אותם דרך git. כל צעד מפנה ל-README של הכלי, שם כל הפרטים. רק צעדים 1 עד 4 הם הבסיס, השאר אופציונלי.

## 0. מה צריך

- שרת או מחשב Linux עם systemd user services (‏`systemctl --user` עובד)
- ‏`git`, ‏`tmux`, ‏`jq`
- ‏[`gh`](https://cli.github.com/) מחובר: `gh auth status`
- ‏Claude Code מחובר, עם Remote Control, כדי לעקוב אחרי הסשנים מ-claude.ai/code או מהאפליקציה
- repo ב-GitHub שאתם עובדים עליו, ו-checkout ראשי שלו על השרת

## 1. clone

```bash
git clone https://github.com/gggilalevi-web/claude-code-toolkit.git
cd claude-code-toolkit
```

## 2. פקודת `s`

```bash
sessions-kit/install-s-command.sh
```

הסקריפט לא נוגע בקובצי ה-rc. הוא מדפיס שורה אחת: מוסיפים אותה ל-`~/.bashrc` (או `~/.zshrc`) ופותחים טרמינל חדש. פרטים: [sessions-kit](sessions-kit/README.md#install).

## 3. ‏sessions-kit לתוך ה-repo שלכם

```bash
sessions-kit/install.sh ~/projects/my-repo --dry-run   # רק מראה מה ישתנה
sessions-kit/install.sh ~/projects/my-repo
```

ההתקנה פותחת PR ב-repo שלכם, וה-checkout עצמו לא מחליף ענף. ממזגים את ה-PR ומריצים `git pull` ב-checkout הראשי. מה מותקן ואיך זה עובד: [sessions-kit](sessions-kit/README.md).

## 4. ה-skill לצ'אט המתכנן

```bash
skills/install.sh ~/Downloads   # בונה parallel-sessions.zip
```

ב-claude.ai מעלים את ה-ZIP: Customize > Skills > ‏**+** > ‏Create skill > ‏Upload a skill. צריך להפעיל קודם הרצת קוד, והצ'אט צריך גישה לקריאה ולדחיפה ל-repo. הנתיב המדויק בתפריט: [skills](skills/README.md#install-upload-to-claudeai).

## 5. תוספות, לפי הצורך

- ‏[session-autostart](session-autostart/README.md): מפעיל לבד סשן שהצ'אט שחרר, בלי להקליד `s N` בשרת. מתקינים רק אחרי שה-PR של שלב 3 מוזג:
  ```bash
  session-autostart/install.sh ~/projects/my-repo
  ```
  מרגע שהוא מותקן, הצ'אט המתכנן מפעיל את הסשנים בעצמו: כותב סימון `go/<date>/<N>` בענף `plan` ובודק שהסשן התחיל. אומרים לו פעם אחת שה-repo במעקב.
- ‏[claude-retry](claude-retry/README.md): כשסשן נתקע על ניתוק או על שגיאת API חולפת, מקליד בשבילכם `try again`:
  ```bash
  claude-retry/install.sh
  ```
- ‏[project-docs](project-docs/README.md): תבניות למסמכי הפרויקט שגרים ב-repo (PRD, ‏ERD, החלטות stack, אבני דרך, מסמך בקרה). מעתיק ל-`docs/` בלי לדרוס קבצים קיימים:
  ```bash
  project-docs/install.sh ~/projects/my-repo
  ```

אפשר גם להריץ את שלבים 2 עד 5 בפקודה אחת. היא מריצה את המתקינים של הכלים לפי הסדר ונעצרת בכישלון הראשון. מריצים שוב אחרי המיזוג של שלב 3, כדי ש-session-autostart יותקן:

```bash
./install.sh --repo ~/projects/my-repo --all --dry-run   # רק מדפיס את הפקודות
./install.sh --repo ~/projects/my-repo --all
```

## 6. היום הראשון

1. פותחים צ'אט חדש ב-claude.ai, בפרויקט שה-repo מחובר אליו וה-skill פעיל בו.
2. שואלים: "מה עושים היום?". הצ'אט קורא את ה-repo, בונה תור, כותב את הפרומפטים לענף `plan` ונותן שורה אחת לכל סשן, עם `s N`.
3. בשרת, בתוך ה-repo:
   ```bash
   s 1
   ```
   עם session-autostart הסשן עולה לבד, בלי `s`.
4. הסשן עובד בענף וב-worktree משלו. שאלות ותוכניות הוא כותב לקובץ ה-handoff שלו, והתשובות חוזרות דרך ענף `plan`. לא צריך להסתכל בטרמינל.
5. כשה-PR מוכן, הצ'אט מביא לכם אותו לאישור. עונים במילת האישור שקבעתם (למשל "מאשרת"), והצ'אט כותב לסשן `Approved, merge`.
6. הסשן ממזג, מוחק את ה-worktree שלו, וכותב בשורה האחרונה:
   ```
   Finished. You can close this window.
   ```

איך הערוץ עובד, מה עושים כשסשן מפסיק להאזין, ואיך מודדים זמנים: [`docs/sessions.md`](docs/sessions.md).
