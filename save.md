# Save a continue-plan before the session is cleared

`run save.md` (or any ask to save a plan, a hand-off, or a continue-plan) writes
one Markdown file that lets a fresh session, with no memory of this one, carry
on the work. The prompt needs to name neither a folder nor a file name; these
rules pick both. `load.md` reads such a file back (`run load.md for plan.md`).

## Where the file goes

- Write it into `todo/sessions/` under the root of the project the work is in
  (the repository's top folder, `git rev-parse --show-toplevel`). Create the
  folder when it is missing.
- That folder must stay out of git. Check it with `git check-ignore -v
  todo/sessions/<file>`; when nothing ignores it, add `/todo/` to the
  repository's `.git/info/exclude` (never to a tracked `.gitignore`).
- Name it `plan.md` when the work it describes has not started, and
  `continue-plan.md` when the session already did part of it.
- Never overwrite an earlier plan: when the name is taken, add the date and a
  sequence number (`continue-plan-2026-01-31-2.md`).
- A prompt that names its own folder or file name wins over these defaults.

## What the file holds

The file is the next session's only source; hence it repeats every fact the work
needs, in full; it never points at "the above", the chat, or the session's
temporary folder.

- **The ask:** the user's prompt(s) that the plan carries out, quoted word for
  word, then each task of it as a numbered item with its status (done, partly
  done, not started), and what is left for each.
- **Answers owed:** each question the user asked that the session has not
  answered yet, with the facts found so far.
- **The code:** the repository path, the branch, the relevant commits (by
  subject and hash), and the uncommitted or staged state (`git status`).
- **Build:** the exact command(s) that build what the work changes, with their
  flags, the build folder, and any step that must come first.
- **Run:** the exact command(s) that run the tests or the program, with their
  environment variables, their working folder, and where their logs land.
- **Debug:** how to look into a failure: the debugger command, how to run one
  test or one data row, the logs a helper process writes, and the switches
  that make a crash readable.
- **Modes in force:** every session mode that is on (such as an open
  `report-start` window, with the report file it updates, or `be non-stop`,
  with its decision log), and every report file the work keeps current.
- **Running jobs:** each background job still running or stopped, and how to
  check, resume, or restart it.
- **Limits met:** what got in the way (memory, disk, time limits, a tool that
  is missing) and how the session worked around it.
- **Standing instructions:** the user's instructions from this session that no
  rule file holds yet (a preference, a ban, an order of work).
- **Still open:** the numbered open questions, as the last section.

## What the file never holds

- Passwords, tokens, keys, or other secrets, even ones the user typed in the
  session. Name where the user keeps them instead.
- Rules that a rule file already states; point to that file by name.

## Keep the plan's tools with it

Copy each script, generator, or helper the plan depends on out of the session's
temporary folder into the plan's folder (for example `todo/sessions/tools/`),
and refer to the copies by their path relative to the project root. A temporary
folder may be gone when the next session starts.

## Show where the file landed

End the reply that wrote the file with its absolute path, on a line of its own.
