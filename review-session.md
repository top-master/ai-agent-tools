# `review-session`: hand the session review to a fresh Claude run

This is a rule file for AI agents. When you are sent here, read all of it
and do what it says.

## Why a fresh run

A session cannot reliably review its own work in place: asking the same run
to sit in judgment of itself can trip a false-refusal safeguard. So this
rule does not review the work inline. Instead it writes a plan of what to
review, then hands that plan to a fresh, separate Claude run (on the review
model) that carries out the review with no memory of having done the work.

## What to do when `review-session` triggers

1. Build the review plan (see "What the plan says" below) as plain text.
2. Save the plan to a NEW file in the system temp folder, with a random
   suffix so parallel runs never collide. Use the OS temp-file maker, for
   example `mktemp` on Linux and/or macOS
   (`mktemp "${TMPDIR:-/tmp}/review-session-XXXXXX"`), which returns the
   full path of a fresh file. Keep the X's at the END of the template: the
   BSD (macOS) and busybox `mktemp` only fill in trailing X's, so a `.md`
   ending there would fail. The script takes any plan-file name, an `.md`
   ending is optional. Write the plan into that file.
3. `cd` into the root of the repository whose work is being reviewed. When
   more than one repo was touched, name each repo's absolute path inside the
   plan and cd into the main one.
4. Run the sibling script with the plan's full path, plus any args the prompt
   passed (see the sub-rules below):
   `~/AGENT-tools/review-session.sh <plan-file-path> [args]`. By default the
   script runs the review in a PERSISTENT tmux session IN THE BACKGROUND, so it
   leaves the user's current view alone and showing the review's own output is
   not this run's job. Tell the user the session name the script prints and the
   attach command it prints, so they can watch and read the review when they
   want. By default the script OPENS claude interactively in that session with
   the plan as its prompt, so its work is visible; with `--cat` it instead pipes
   the plan into a headless `claude -p` (no live UI). With `--show` the script
   attaches to (or switches to) that session at once; with `--no-tmux` the
   review runs headless in the foreground and its output comes straight back.

## What the plan says

The plan is the whole prompt the fresh run sees, so it must stand on its own
with no memory of this session. Write it so a run that never saw the work can
carry out the review.

"Pass X as the plan" (for example `review-session: pass my previous message and
your responses as the plan.`) means: X becomes the before-review content of this
plan file, that is, the prompt the fresh review-model (Fable) run reads. Include
X concretely here (the named prompt(s) and this run's responses to them, quoted
or faithfully summarized) so the fresh run can review it with no session memory.
This "pass" is about plan CONTENT and is distinct from `args:` (and `--resume` /
`--show` / `--cat`), which pass flags to the script, not content to the run.

- State the plain, constructive intent first: review already-applied work in
  this repository, find mistakes, fix them, and list the issues. A calm,
  intent-first, reason-it-through framing keeps the fresh run from falsely
  refusing.
- Do not copy the global rules into the plan. The writing rules (em-dash
  handling, `and/or` in place of a bare slash, the 80-column wrap, US-English,
  plain language, and the rest) already live in `~/AGENT-tools/AGENTS.md`, which
  the fresh run loads through the target repo's `AGENTS.md`. Restating them
  bloats the plan and drifts out of date. Open the plan with one line that
  points at them, for example `While following the global rules (at
  ~/AGENT-tools/AGENTS.md), handle the following:`, then give only the
  review-specific task.
- Do not tell the run to change, pick, or name its own model, and do not
  frame the task as a model judging itself. The script already set the model;
  the plan is just an ordinary review task.
- Describe the `before-review` state concretely: the earlier prompts and what
  was done in response (including changes the run asked the user to make and
  the user then did), or the subset named by the keyword suffix.
- Ask for both halves: fix the mistakes found, then list what the issues
  were. Finding no issues is a valid outcome; say so plainly. The corrected
  result is the `after-review` state.

## Sub-rules: how the keyword works

- Trigger: the keyword `review-session` in the user's prompt.
- The keyword works like `after done` (see "Strict order of numbered prompt
  tasks" in the main rule file): queue the review to run only after the rest
  of the prompt's tasks are fully finished, and do not let it change the
  surrounding tasks in any way (no reordering, no scope changes).
- The keyword may carry a further instruction about WHAT to review, written
  as `review-session: <instruction>` and closed by `;` or `.` (the shape
  `review-session: ... ;` or `review-session: ... .`). Fold that instruction
  into the plan.
  - Example: `review-session: last 5.` means: only review the previous 5
    prompts and the related changes made in response.
  - With no such suffix, review the whole session.
- Passing args to the script: when the prompt contains `args: <arguments>`
  (closed by `;` or `.`), append `<arguments>` to the script call after the
  plan path: `review-session.sh <plan-file-path> <arguments>`. `args:` can
  carry any arguments the script takes. The `--no-tmux` option (run the review
  in the foreground instead of a persistent tmux session) is used only when the
  prompt asks for it this way, as `args: --no-tmux`; never add `--no-tmux` on
  your own.
- Resuming the reviewed session for context: when the `review-session: ...`
  prompt mentions `--resume`, or its alias `--fork` (either one, on its own,
  with no `args:` needed), pass THIS run's own session id to the script as
  `--resume <id>`. Read the id from the `CLAUDE_CODE_SESSION_ID` environment
  variable (the id of the session being reviewed). Both words mean the same
  here and make the same `--resume <id>` call; the script turns that into
  claude's resume-and-fork. The fresh review run then gets the whole session
  as context on top of the plan. When neither `--resume` nor `--fork` is
  mentioned, call the script without it and the review works from the plan
  alone, as before.
- Showing the review at once: when the `review-session: ...` prompt mentions
  `--show` (on its own, with no `args:` needed), pass `--show` to the script so
  it attaches to (or switches to) the review session right away. Without a
  `--show` mention the review stays in the background and the user's current
  view is left untouched.
- Piping the plan instead of typing it: when the `review-session: ...` prompt
  mentions `--cat` (on its own, with no `args:` needed), pass `--cat` to the
  script. The script itself decides what each mode does: by default it opens
  claude interactively with the plan as its prompt so the work is visible, and
  with `--cat` it pipes the plan into a headless `claude -p` instead.
