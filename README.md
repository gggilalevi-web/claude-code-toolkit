# claude-code-toolkit

אוסף כלים קטנים שבניתי סביב שיטת העבודה שלי עם Claude Code: כמה סשנים שרצים במקביל
בתוך tmux, כל אחד בענף משלו, עם ערוץ מסודר לשאלות, לאישורים ולמסירת עבודה. כל כלי
פותר בעיה אחת שנתקלתי בה בעבודה היומיומית, ואפשר להשתמש בו גם בלי לאמץ את כל השיטה.

## הכלים

| תיקייה | מה הוא עושה | דרישות |
|---|---|---|
| [`claude-retry`](claude-retry/) | כשסשן של Claude Code נתקע על שגיאת API חולפת (`Connection lost`, `Overloaded`, 5xx), מקליד בשבילך `try again`. בודק קודם שה-API באמת זמין, ומנסה שוב אחרי 1, 3 ו-10 דקות לפני שהוא משאיר לך את הטיפול. | Linux עם systemd user services, tmux, python3, curl. Claude Code שרץ בתוך tmux |
| [`sessions-kit`](sessions-kit/) | כמה סשנים של Claude Code במקביל על אותו repo, כל אחד ב-worktree ובענף משלו. ענף `plan` משמש ערוץ לפרומפטים ולתשובות, וכל סשן כותב קובץ handoff משלו. Stop hook מחכה לתשובה וממשיך את הסשן לבד, וכשהוא מפסיק להאזין הוא אומר את זה במפורש. יש פקודת `s N`, חסימות לדחיפה ל-main ולדחיפה בכוח, ו-`stats.sh` שמודד כמה זמן סשנים באמת לוקחים. מתקינים עם `install.sh` שפותח PR ב-repo היעד | Linux, git, gh מחובר, Claude Code, ‏jq. מומלץ tmux |
| [`session-autostart`](session-autostart/) | תוספת אופציונלית ל-sessions-kit: מפעיל לבד סשן שהצ'אט המתכנן שחרר (קובץ `go/<date>/<N>` בענף `plan`), כך שאף אחד לא צריך להקליד `s N` בשרת. עוקב אחרי כמה repos לפי קובץ רשימה, מנסה כל שחרור פעם אחת בלבד, ומריץ רק את `start.sh` של ה-repo עם מספר שעבר בדיקה | Linux עם systemd user services, ‏tmux, ‏git, ‏Claude Code, ו-sessions-kit מותקן בכל repo |
| `coordinator` | בקרוב: artifact ב-claude.ai שמתאם בין הסשנים | בקרוב |
| [`skills`](skills/) | skill ל-claude.ai בשם `parallel-sessions`, שמלמד את הצ'אט המתכנן לנהל את הסשנים דרך sessions-kit. הפרומפטים נכתבים לענף `plan` ולא מודבקים בצ'אט. התוכנית היומית בנויה כתור, וההערכות מבוססות על הנתונים של `stats.sh`. הצ'אט עונה בעצמו על שאלות טכניות ומעביר לבעלים רק החלטות עסקיות. הוא ממזג רק אחרי אישור מפורש ועוקב ברקע אחרי סשנים שנתקעו. ‏`install.sh` אורז ZIP להעלאה | חשבון claude.ai עם skills והרצת קוד. ‏sessions-kit מותקן ב-repo. ‏python3 לאריזה |

## התקנה

כל כלי מותקן לבד, מתוך התיקייה שלו. ההוראות ב-README של כל כלי. לדוגמה:

```bash
git clone https://github.com/gggilalevi-web/claude-code-toolkit.git
cd claude-code-toolkit/claude-retry
./install.sh
```

## רישיון

[MIT](LICENSE)
