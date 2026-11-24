# claude-code-toolkit

אוסף כלים קטנים שבניתי סביב שיטת העבודה שלי עם Claude Code: כמה סשנים שרצים במקביל
בתוך tmux, כל אחד בענף משלו, עם ערוץ מסודר לשאלות, לאישורים ולמסירת עבודה. כל כלי
פותר בעיה אחת שנתקלתי בה בעבודה היומיומית, ואפשר להשתמש בו גם בלי לאמץ את כל השיטה.

## הכלים

| תיקייה | מה הוא עושה | דרישות |
|---|---|---|
| [`claude-retry`](claude-retry/) | כשסשן של Claude Code נתקע על שגיאת API חולפת (`Connection lost`, `Overloaded`, 5xx), מקליד בשבילך `try again`. בודק קודם שה-API באמת זמין, ומנסה שוב אחרי 1, 3 ו-10 דקות לפני שהוא משאיר לך את הטיפול. | Linux עם systemd user services, tmux, python3, curl. Claude Code שרץ בתוך tmux |
| `sessions-kit` | בקרוב: הקמה וניהול של סשנים מקבילים, ענף ו-worktree לכל סשן, קובץ handoff וערוץ תשובות | בקרוב |
| `coordinator` | בקרוב: artifact ב-claude.ai שמתאם בין הסשנים | בקרוב |
| `skills` | בקרוב: skills לעבודה עם השיטה | בקרוב |

## התקנה

כל כלי מותקן לבד, מתוך התיקייה שלו. ההוראות ב-README של כל כלי. לדוגמה:

```bash
git clone https://github.com/gggilalevi-web/claude-code-toolkit.git
cd claude-code-toolkit/claude-retry
./install.sh
```

## רישיון

[MIT](LICENSE)
