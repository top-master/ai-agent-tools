# `features-*.md` files in `./todo/`

When the user asks for one of these files — phrasings include
`Create features-*.md`, `Create features-<slug>.md`,
`save it in features-...md`, `add to the .md the following
prompt`, or any minor variation that names a file under
`./todo/features-*.md` — follow this protocol exactly. The user
relies on the structure being stable enough that they can scan
multiple files for the same anchors.

## Create all first, then check all, then fix all

When one request asks for more than one of these files — for example
"create feature*.md files for X, Y, and Z", or a batch of
"After done; …" follow-ups — do the work in three steps, in order.
Do not do one file all the way through and then start the next one.

1. Make-all step. Write every file that was asked for first. Do not
   start checking the code or fixing the code until all the files
   exist.
2. Check-all step. Only after all the files exist, go back and check
   each file against the code that is there now (the real, current
   build). For every thing a file says, find the matching code and
   prove the code really does it — follow the path from start to end,
   the same careful way the "double-check without changing the .md"
   step below tells you to. This step does not change the .md files.
3. Fix-all step. Where the check finds code that is missing, wrong,
   or only half-matching what a file says, change the code so it
   matches the file (re-implement it). Run the tests for that part
   again. A file is only done when the code truly does what the file
   says.

Show the check-all step as the same `Requirement | Status` table the
Verification section uses. Do not say the whole request is finished
until every file has been made, checked against the code, and every
gap fixed.

## File location and naming

- Always make the file inside the `todo/` folder, at the path
  `./todo/features-<slug>.md` (start counting from the top folder of
  the manager repo). Do not put it in any other folder. See the
  "These files are never saved by git" rules below.
- Derive `<slug>` from the topic of the prompt — short kebab-case,
  one or two words (`preview`, `preset`, `preview-back`, `trace`).
  When the user names the slug literally, use their slug verbatim.
- If a `features-<slug>.md` already exists for the same topic, do
  not overwrite it. Append the new prompt as a new addendum
  section (see below) on top of the existing file.

## These files are never saved by git

These files are just notes. They live only on the one computer you
are working on. Git must never save them. Follow every rule below.

- The `todo/` folder is written down in the `.gitignore` file. That
  tells git to skip everything inside `todo/`. So a file in `todo/`
  is never tracked, never committed, and never pushed.
- Always keep these files inside `todo/`. Never make one in any other
  folder. For example, do not make a new `features/` folder at the
  top of the repo and put them there. A file outside `todo/` is not
  skipped by git, so git would save it. That is wrong.
- The file name starts with `feature` and ends with `.md` (for
  example `features-<slug>.md`). The folder is what keeps it out of
  git — not the name — so the folder must be `todo/`.
- Never run `git add` on these files. Never commit them. Never push
  them. If you already did this by mistake, undo it: take the file
  back out of git (for example with `git reset` so the save is
  removed), then make sure the file sits inside `todo/`.
- Because git skips `todo/`, `git status` will not show these files.
  That is normal and correct. It does not mean the file is missing.
- Each computer has its own `todo/` folder with its own copy of these
  notes. They are not shared through git.

## Coverage — every prompt, including the queued ones

- The protocol covers **every** prompt the user sends, not only the
  ones still on screen when the run starts. A prompt that arrived
  while an earlier prompt was still being processed — queued behind
  it, interrupting it, or batched as one of several `After done; …`
  follow-ups — earns its own `features-*.md` file (or addendum)
  exactly like a standalone prompt does.
- Being busy with a previous prompt is never a reason to skip
  saving a later one. Before reporting a feature run finished, walk
  back over every prompt the user sent during the run and confirm
  each is captured in some `features-*.md` file; create the missing
  ones.
- When several follow-up prompts adjust the same earlier `.md`,
  route each into that file as its own `## Original prompt addendum
  (unchanged)` section. When a follow-up opens a new topic, give it
  its own `features-<slug>.md` even if it was typed mid-processing.

## Required sections, in order

1. `# features-<slug>` — file heading, no other prefix.
2. `## Original prompt (unchanged)` — the user's prompt verbatim,
   no edits, no summarisation, no formatting fixes, no spelling
   corrections. The literal text the user typed, paragraph breaks
   preserved.
3. `## Original prompt addendum (unchanged)` — one section per
   follow-up prompt the user routes into the same .md (for
   example "add to the .md the following prompt, and handle it as
   well"). Repeat the section heading for each addendum; do not
   collapse multiple addenda into a single block.
4. `## Relation` — name the `features-*.md` file(s) this prompt
   adjusts or builds on, linked as `[[features-<slug>]]`, with a
   one-line why. Use `None — …` when it stands alone. Placed right
   after the prompt/addendum sections. On an *existing* file you may
   add or edit only this section — never another section.
5. `## Understanding` — your reading of the prompt. Break the
   prompt's distinct asks out into numbered or `###` sub-sections
   so the user can scan which interpretation matched which ask.
   Name files, classes, and call-sites the work will touch so the
   user can sanity-check the scope.
6. `## Plan` — typically a markdown table of `Step | Repo | File |
   Notes` columns; bullet lists are acceptable when the work is
   too small for a table. Each row names a concrete file, not a
   vague verb.
7. `### Assumptions worth flagging` — numbered list of every
   decision you made on the user's behalf (default values, naming
   choices, deferred edge cases). One line each so the user can
   redirect any single assumption without rereading the whole
   plan.

## Verification — "double-check without changing the .md"

When the user invokes the double-check phrasing — `compare against
the .md`, `compare everything with the .md file without changing
the .md file`, `re-read the .md`, `review all ./todo/feature*.md
files without changing them`, or any variation that names a
read-only walk against the file — follow this:

- Read every `features-*.md` file the user named (or all of them
  when the phrasing is "all", "every", or the plural form). Do
  **not** modify any of them during the walk — not even a
  whitespace fix, not even to add a "verified" marker.
- Walk each numbered requirement / bullet / row from the prompt
  sections (not the Understanding or Plan sections — those are
  yours, not the user's). For each requirement, name the
  committed file and a one-line evidence sentence.
- **Verify the MECHANISM, not just that something exists.** When the
  prompt named a specific approach — `extends TagField`, "a React
  dialog (not the browser `confirm`)", "a shared class", "a
  migration", "render each as a chip" — confirm the committed code
  actually uses *that* mechanism. A look-alike substitute (a sibling
  that mimics the class, a `window.confirm` where a dialog was asked
  for, a hard-coded value where a class was asked for) is **not**
  ✅ — it is a scope reduction (see the root rule *Never reduce a
  prompt's scope to save effort*) and must be reported as ⚠️ with the
  substitution named. Trace the behaviour end-to-end; "a function
  with the right name exists" is not evidence it does what was asked.
- **For "shows / displays / is visible / renders" prompts, prove it
  actually renders — not that the element exists in the JSX.** A
  component can be in the tree and still be invisible: zero/percentage
  height that collapses, an asset that 404s, a wrong aspect-ratio that
  squashes a wide/transparent image into a speck, `display:none`, a
  z-index cover, or an unloaded data URL. To clear such a requirement
  you MUST do at least one of: render it in a `.spec` and assert the
  element is present with non-zero size and the right asset; open the
  actual asset to confirm it is not blank/transparent and that its real
  shape matches the box it is placed in; or trace the size/source/
  aspect values to a visible result. "The mark `<div>` is rendered"
  is NOT evidence the watermark is visible. If no behaviour spec covers
  a visible feature, that gap is itself a ⚠️ — add the spec.
- Report the walk in the chat as a markdown table with `Requirement
  | Status` columns. Use `✅` only when the work is on disk, committed,
  *and* uses the mechanism the prompt named; use `⚠️` when partial /
  stubbed / deferred / substituted and name the specific gap; never
  use `✅` for "I plan to do this".
- Older `features-*.md` files in `./todo/` describe shipped work
  from earlier sessions, not pending work. Spot-check by grepping
  the codebase for the named artifacts (class names, permission
  slugs, route paths) before reporting them as "still pending" —
  the verbatim presence of a `features-*.md` file is not by
  itself evidence that the work is outstanding.

## Stickiness

- The `## Original prompt (unchanged)` and `## Original prompt
  addendum (unchanged)` sections are write-once. Once they capture
  the user's verbatim text, they are never re-edited, not even
  when the surrounding plan changes.
- The `## Understanding` and `## Plan` sections may be updated
  *before* verification when scope changes (for example when a
  follow-up addendum reorders rows, like the `features-preview.md`
  row-2 ordering update). They may **not** be edited during
  verification — verification is read-only by definition.

## Update feature .md files

When the user invokes the "update feature*.md" phrasing (any wording that
asks to update one of these files after its feature changed, shipped, or got
corrected, for example "update feature*.md files"), updating means exactly
the following, and never anything destructive.

- Add every new prompt that drove the change as its own `## Original prompt
  addendum (unchanged)` section, verbatim and write-once, the same way
  addenda are added elsewhere. Capture the queued prompts and the answers to
  clarifying questions too, one section each.
- Never remove or rewrite the older `## Original prompt` / `## Original
  prompt addendum` sections, nor the original `## Understanding`. They stay
  as the record of what was asked and understood at the time.
- Add, or refresh, a final `## Merged conclusion` section that MERGES the
  current conclusion with the older one. Merging keeps BOTH: restate the
  earlier conclusion's still-true facts, add the latest build's conclusion,
  and reconcile any divergence (where the shipped design differs from the
  earlier plan, say so and why) rather than overwriting the earlier
  conclusion. Name the shipped commits and/or artifacts, and call out
  anything still pending.
- "update" ALSO double-checks, the same way the Verification section above
  does, with one difference: the thing you verify is the final
  `## Merged conclusion`, not the prompt requirements. For each claim in the
  merged conclusion (a shipped behavior, a route, a column, a commit, a
  "still pending"), name the committed file and a one-line evidence sentence,
  and verify the MECHANISM rather than that a same-named thing exists. Report
  it as the `Requirement | Status` table. A claim the code does not actually
  back is `⚠️`; fix the conclusion to match reality (never the reverse), or
  fix the code, before calling the update done.
- On an existing file, "update" lets you touch only three things: the new
  addenda, the `## Relation` line, and the `## Merged conclusion` section.
  The write-once prompt sections and the original `## Understanding` stay
  untouched.

## Sync feature .md files

When the user invokes the "Sync feature .md files" phrasing, run
this exact prompt:

> After done; scan feature*.md files, and add more .md files based on
> prompts that are not saved yet — including prompts that arrived while
> an earlier prompt was still being processed (queued, interrupting, or
> batched follow-ups). However, .md files that adjust a
> previous .md file's prompt should mention that previous .md file's
> name in the Relation section, however, you are only allowed to edit
> the relation section of already existing .md files, and actually
> adding such relation to existing feature*.md files is what you
> should do always.
