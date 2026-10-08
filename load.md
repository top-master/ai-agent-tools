# Load a saved plan and carry it out

`run load.md` (optionally `for <file>`, such as `run load.md for plan.md`) finds
a plan that `save.md` wrote, restores the session it describes, and carries the
work on. The prompt needs no folder; these rules find the file.

## Find the file

- Start from the root of the project the session works in
  (`git rev-parse --show-toplevel` from the working folder).
- With a file name given, look in this order, and take the first hit:
  `<root>/todo/sessions/<file>`, then `<root>/todo/<file>`, then
  `find <root>/todo -name '<file>'`. A name given without `.md` gets it added.
- With no file name, take the newest `.md` in `<root>/todo/sessions/`.
- When the working folder is in no repository, or nothing matches there,
  search the projects folder (`find ~/projects -path '*/todo/*' -name
  '<file>'`); when that finds more than one, take the newest and name the
  others in the reply.
- When nothing is found at all, say so with the places searched; do not guess
  a plan.
- Name the file you loaded, by its absolute path, in the first reply.

## Restore the session before any work

- Read the whole plan first; it is the user's instruction for this session,
  just like a prompt (it quotes their ask word for word).
- Re-read the rule files the plan names, and the ones `AGENTS.md` loads,
  whatever their modified-time: a fresh session has none in memory.
- Turn on every mode the plan lists as in force (an open `report-start`
  window with its report file, `be non-stop` with its decision log), as if the
  user had just typed it.
- Copy back nothing from the plan's `tools/` folder into the project; run
  those scripts from where they are.

## Check the plan against the present

Time passed between the save and the load, and the user may have changed
things. Before acting on a fact in the plan, check it:

- git: the branch, the tip, `git status`, and whether each commit hash the
  plan names still resolves (a fold or rebase may have rewritten it; then
  find the commit by its subject).
- Jobs the plan calls running or stopped: whether they still run, and what
  their logs show now.
- Files, paths, and test results the plan quotes: whether they still hold.

Where the present differs from the plan, follow the present, and say what
differed in the reply.

## Carry the work on

- Do the plan's tasks in its order, skipping those it marks done, and follow
  every standing instruction and limit it lists.
- Ask for a secret the plan names but does not hold (it never stores one)
  only when the work reaches the step that needs it.
- Leave the loaded file as it is. Progress lands in the reports and the code;
  when the work stops before the end, `run save.md` writes a new
  continue-plan beside it.
- End with the plan's `Still open` items that remain, merged into the
  session's own numbered `Still open` list.
