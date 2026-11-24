# plan

The planning channel for parallel Claude Code sessions (sessions-kit). This branch is an orphan and is never merged. The project owner and the planning chat write it; sessions only read it. See `docs/sessions.md` on `main`.

```
prompts/<YYYY-MM-DD>/<N>.md    the prompt for that day's session N; first line "Session: <name>"
replies/<name>/<NNN>.md        replies to session <name>: 001, 002, ...
stats/sessions.tsv             measured durations, written by scripts/session/stats.sh
```

Prompt header:

```
Session: <name>
Lane: <lane>
Size: S|M|L          (optional)
Estimate: <h>        (optional, from stats.sh)
Branch/worktree: s/<name> in ../claude-code-toolkit-<name>
Allowed scope: ...
Do not touch: ...
```

A session starts with `s <N>` (or `scripts/session/start.sh <N>`) in the repo's main checkout and answers through `handoffs/<name>.md` on its branch `s/<name>`.
