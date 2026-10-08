# Report-review rules

Rules for a REVIEW SESSION over an existing one-off `.html` report -- the kind
`report-html.md` produces. The shared rule base redirects here when a prompt
contains `report-review` or `report-start` (either spelling opens the same
session). The keyword only OPENS the window; on its own it changes nothing.

## The review window: update the report as we go

- `report-start` / `report-review` marks the start of a review of ONE existing
  report: the report the prompt names, or -- when it names none -- the most
  recent report produced this session (the same file `report-html.md` last
  wrote). Remember that file's path for the whole window.
- From that keyword until the user says `report-end;`, apply each prompt to the
  report AS IT ARRIVES: update the report file that same turn so it always
  reflects the latest state. Do NOT wait for `report-end;` to make the first
  write. (Still ask about a genuine ambiguity before writing it.)
- Within one window there is a SINGLE current status, and each prompt ALTERS
  THAT LATEST STATUS IN PLACE. Superseded wording of the current status is
  overwritten; do NOT stack a new status per prompt, and do NOT keep a collapsed
  snapshot of each intermediate wording. The by-default-collapsed
  previous-status block belongs to a NEW `report-start` (see the report-end
  rule below), never to individual prompts inside one window.
- Only content the user's prompts actually reshape may change; leave the rest of
  the report as it stands. Keep the same file, chrome, and palette throughout
  (still obey `report-html.md`).
- The window stays open across as many prompts as it takes; only the literal
  `report-end;` closes it. Re-check every incoming prompt for that token, since
  any of them may be the one that ends the window.

## `report-end;` -- finalize the current status; a later `report-start` stacks

`report-end;` closes the window. Because the report was kept current as the
window ran (see the section above), this is a FINALIZE pass, not the first
write: make sure the report reflects the final state of everything discussed,
then print its ABSOLUTE path. It stays the SAME file, identity, path, chrome,
and palette throughout (still obey `report-html.md`); a window never spins up a
second report.

- WITHIN one window there is ONE current status: superseded facts are
  overwritten in place as the discussion moves on. You are NOT required to keep
  every intermediate wording -- the report shows where things landed, not a pile
  of each step. Only content the prompts reshaped changes; the rest stands.
- STACKING happens across windows, per SESSION not per prompt: when a LATER
  `report-start` opens a NEW window on the same file, first move the previous
  window's final status into a COLLAPSED `<details>` (summary `Previous status`
  and/or the prior session's label, closed by default), then write the new
  window's current status on top (newest first). That per-session snapshot is
  the ONLY place old status is retained; nothing is lost, and nothing accretes
  from prompt to prompt within a window. For a report that a script
  generates, the script does this move (for `tools/qt/gen_report.py`, its
  `--archive=<label>`; see `platforms/qt.md`).
- Capture the discussion behind the CURRENT state so a reader who never saw the
  live replies still gets it: fold the relevant user prompt(s) and the agent's
  reply INTO the expandable the finding lives in, co-located and in order, same
  chrome. Keep this current with the status -- when a point is superseded, its
  stale exchange is overwritten along with it, not stacked. A prompt about no
  single card (a global-rule tweak, a whole-report instruction) goes in the
  section it most relates to, or a short "review notes" card. Quote faithfully;
  do not paraphrase detail away.
- The "review notes" card is an expandable like every other part of the
  report: `<details class="review" open><summary>Review notes (this
  window)</summary> ... </details>`, open by default, and toggled by the page's
  Expand All and Collapse All buttons together with the rest. Never a plain
  `<div>` with an `<h3>` title, which no button can close. A card moved into a
  collapsed `Previous status` block keeps this shape. In a report that a
  script generates, the card sits in the hand-written region that script
  carries over (see `report-html.md`, "A report that a project's script
  generates keeps that script's layout").
- A report that lists deviations keeps a `Solved Deviations` section after the
  open ones, as `non-stop.md` says ("A report that lists deviations keeps a
  `Solved Deviations` section"): a deviation solved later moves there with how
  it was solved, and one the report never listed is added there once solved.
- Record the negative conclusions, not only the wins. Anything surfaced as
  unfixable here, won't-fix, out-of-scope, blocked, deferred, or passing only
  with a caveat MUST land in the report as a first-class finding: the item, its
  current status, and the reason it cannot and/or should not be done here. A
  reader of the report ALONE has to see the item, its status, and the why -- it
  is not enough for the conclusion to live only in a reply. Give each its own
  line and/or card in the section it belongs to (for instance a "won't-fix / not
  applicable" list), beside the items that were fixed.
- After writing, SHOW the report's ABSOLUTE path (per `report-html.md`), every
  time the file changed -- not only at `report-end;` but on each as-we-go update.
  A phrase like "same file", "refreshed in place", or "same report" is NOT enough
  on its own; print the actual absolute path so the reader can open it.

## When a non-stop run closes while this window is open

`non-stop.md` is always on, so a non-stop run can reach its close -- its
"what could be done differently" report -- while a `report-review` window is
still open. When the two modes collide they MUST converge on ONE report file,
never scatter across two:

- The non-stop closing report is NOT a separate `.html`, and NOT a throwaway
  reply the user is assumed to read live. Treat it as one more note in this
  window: fold it into THIS window's single report file as it arrives (as-we-go,
  altering the current status in place), the same as every other note here.
- It lands by the same rules as every other note here: additive and in place,
  co-located with the finding it concerns, same palette and chrome, absolute
  path printed. Its held-back questions, assumptions, alternatives, and any
  negative/won't-fix conclusion each become a first-class entry (per the
  "record the negative conclusions" rule above), not just prose in a reply.
- `non-stop.md` states the identical rule from its side (its "When a
  `report-review` session is already open" section) -- keep the two in step,
  the same way the `report-new` rule below is mirrored in both files.

## `report-new` -- cut a FRESH report file instead of refreshing

`report-new` in a prompt deliberately overrides the "refresh the SAME file"
rule above. Every run is non-stop now (see `non-stop.md`), and each non-stop
close folds its report into the report file, so without a reset reports pile up
on one ever-growing file. `report-new` starts a clean one, and `non-stop.md`
carries the identical rule -- keep the two in step.

- The next report is written to a NEW, distinct filename in the same directory
  and to the same `report-html.md` spec (e.g. add a date/sequence suffix). Do
  NOT overwrite, refresh, or delete the previous report file -- it remains as the
  historical record. Print the new report's ABSOLUTE path.
- The fresh report starts EMPTY of the previous report's points. Carry a prior
  point into it ONLY when (a) it is still blocking something (open, unresolved,
  or deferred-and-still-pending here), or (b) the user's prompt explicitly asks
  about that point or something related to it. Every other point stays only in
  the old file; do not re-list resolved or purely-historical points in the new
  one.
- Once `report-new` has cut the new file, THAT file becomes the one a later
  `report-start`/`report-review` window refreshes and a non-stop close merges
  into -- until another `report-new` cuts the next. A bare `report-new` with no
  other instruction just establishes the new file for the next write; it does
  not by itself demand an immediate report.
