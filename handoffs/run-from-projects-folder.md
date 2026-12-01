# Session: run-from-projects-folder
- Lane: Shared (the planning-chat skill)
- Branch: s/run-from-projects-folder
- Allowed scope: skills/parallel-sessions/SKILL.md; skills/test.sh only if a check there needs a line
- IDs: run-from-projects-folder
- Status: waiting
<!-- Status values: in progress | waiting | done | blocked. "waiting" = questions below, reply comes via the plan branch. -->

## Waiting for
(only while Status: waiting. Numbered; each question with your recommendation. Plans go here too.)
1. PR #11 ready: https://github.com/gggilalevi-web/claude-code-toolkit/pull/11. Merge? Recommendation: yes.

## Log
- claimed; change made; skills/test.sh and root test.sh pass; merged origin/main (no changes)
- PR #11 opened; asked for merge approval

## What changed
- skills/parallel-sessions/SKILL.md, rule 3: new bullet before stage A. `add-project.sh` clones into the folder it is run from, so it runs from the owner's projects folder (`~/projects` unless they keep them elsewhere; the chat asks once). Never a bare `add-project.sh <owner>/<repo>`: always a full line starting with `cd` into that folder.
- Stage A step 2: added the shorter line for a server that already has the toolkit: `cd ~/projects && ~/projects/claude-code-toolkit/add-project.sh <owner>/<repo>`.
- After the run, the chat checks the `clone of <owner>/<repo> at <path>` summary line. Wrong folder: move it, delete the old path's line from `~/.config/session-autostart/repos`, then run `add-project.sh <new path>` again. The delete step is required: session-autostart keeps state per folder name, and `--add-repo` refuses a second path with the same name (session-autostart.sh, README "Repos").
- Half a line: `--update-server` takes no project and runs from anywhere.
- The `git -C ~/projects/<repo> pull` step now notes to use their projects folder if it is another one.

## What to test
- Nothing a session cannot do: wording only; skills/test.sh and root test.sh pass. Optional: re-upload the parallel-sessions skill ZIP to claude.ai so the planning chat uses the new text.

## Open items
- None. add-project.sh unchanged (cloning into the current folder stays by design).

## Needs from others
(anything this session needed outside its scope, one line each: what, where, why)
- None.
