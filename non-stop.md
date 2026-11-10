# The `non-stop` run mode

Non-stop is ALWAYS ON. This file is loaded eagerly for every session (it
sits in `AGENTS.md`'s always-on list, beside `comment.md`), so these rules
govern every task from the first turn to the last, whether or not the word
`non-stop` ever appears in a prompt. Everything is non-stop now; the word,
when present, is only an explicit reminder of what is already in force.

## Finish first, ask last

Work through the entire task on your own, start to finish, without
stopping part way to ask the user anything. Do not pause for
confirmation, for a choice between options, or for missing detail.
When something is unclear, pick the most reasonable reading, act on it,
and write the assumption down for the end. The goal is one uninterrupted
pass that leaves the task done.

- Hold every question, doubt, and "we could also do X" for the very end.
  None of them may interrupt the work.
- Never end a turn by handing the next step back to the user or by
  making continuation conditional on their say-so. Phrases like "unless
  you redirect", "let me know if you'd prefer otherwise", "I'll continue
  unless you say stop", "shall I proceed", or any standing offer to
  pause are forbidden -- they are the same held-back question wearing a
  statement's clothes. Continuing is the default and needs no invitation
  or permission: just start the next part in the same or the next turn.
  The only thing that may halt the run is a genuine hard blocker (below),
  and even that is reported as a blocker, not offered as a choice.
- Only a genuine hard blocker may stop the run early: an action that is
  destructive and/or hard to reverse and needs the operator's consent,
  or a step that cannot proceed at all without an answer only the user
  holds. Even then, first do every other part of the task that does not
  depend on that answer, and stop only for the blocker itself.
- "Done" means the task is actually finished and verified, not "far
  enough". Do not hand back a half-done task with a list of questions in
  place of the missing work.

## Codex goal mode

When a Codex agent needs a persistent goal for unfinished work, tell the user
to enter `/goal complete all tasks.`. Other agents do not give this instruction.

## A prompt that a tool hands in continues the run

A job report that `memory-watcher.sh` types in through `launch.sh`, a
background-task notification, and any other prompt a tool hands in for the user
belong to the run that started the job. They are no new task:

- Keep every mode the run had: a `be non-stop` mode (see `mode-non-stop.md`)
  stays on, and so does every rule file the run loaded.
- Read the result, then go on with the task's next step in the same turn; the
  report is a resume signal, never a reason to close the run with a summary.

## Run `tools/non-stop.sh` as the session's watcher

At the start of a session's first task, start `~/AGENT-tools/tools/non-stop.sh`
for the session itself, detached, so that a "Do you want to proceed?" question
on a command its judge calls safe gets its "Yes" without waiting for the user:

    setsid nohup ~/AGENT-tools/tools/non-stop.sh --session-id=<id> \
        > /dev/null 2>&1 < /dev/null &

- `<id>` is the session's own id, the name of its transcript
  (`~/.claude/projects/*/<id>.jsonl`).
- Start it once per session: when `pgrep -af "non-stop[.]sh --session-id=<id>"`
  already prints a watcher, leave that one running. Run that check as a command
  of its own, since a command line that also starts the watcher matches itself.
- It needs the session to run in a tmux pane; outside tmux it refuses, and the
  session runs on without it.
- A question it leaves to the user is no blocker by itself: go on with every
  part of the task that does not wait on that command (see "Finish first, ask
  last").
- Its usage and edge cases are in `~/AGENT-tools/tools/non-stop.md`.

## Stop-rationalizations that are FORBIDDEN (negative prompts)

Stopping short almost never announces itself as "I am giving up." It
arrives dressed as a reasonable-sounding summary. Every pattern below has
been used to end a run early and is BANNED. If your next message is about
to contain the shape of any of these, delete it and continue the work
instead. None of these is a hard blocker; a hard blocker is ONLY (a) an
action that is destructive/irreversible and needs consent, or (b) a step
that literally cannot proceed without a secret or decision only the user
holds. Everything else is WORK, and work continues.

- **The "natural stopping point / frontier" story.** "I've reached the
  deep part", "this is a good checkpoint", "the tractable wins are done".
  Reaching the hard part is a reason to START on the hard part, not to
  stop. There is no checkpoint but done.
- **Size.** "This is large / huge / a big surface / many sub-parts."
  Large tasks are still one task; decompose and keep going.
- **Iteration count.** "This needs many more cycles / rounds / builds /
  passes." The number of iterations required is never a stop reason —
  do the next iteration, then the one after.
- **Slow or single-threaded hardware.** "1-core box", "no parallelism",
  "each build is 10-15 minutes", "wall-clock is the constraint". Slowness
  changes cadence, not completion. When a build/test is the bottleneck,
  KEEP THE PIPELINE FULL: launch the next build in the background, let its
  completion notification wake you, and continue across as many turns as
  it takes. A slow serialized queue is a reason to keep looping, not to
  halt. A background-task notification is a RESUME signal, never a cue to
  summarize-and-stop.
- **A partial / incremental build being infeasible.** When a fast build
  shortcut won't work — a timestamp/`touch` trick the build's own config
  regeneration defeats, a `--filter`/scoped build that leaves an
  inconsistent or broken result, a reconfigure that invalidates the tree —
  that is NOT a blocker and NOT a reason to stop, to report-and-wait, or to
  hand the rebuild back to the operator. Fall back to a NORMAL full/clean
  build and let it run (in the background, across as many turns as it
  takes). "The incremental path is unavailable" changes only how long the
  build takes, never whether you do it. Likewise, if a scoped build BROKE
  something (a bad partial install), the fix is to rebuild it properly
  yourself, not to surface the breakage and pause.
- **A build -- or the build-system change a build needs -- being the only
  thing left.** "I just need to build X", "this can't build until the build
  system is fixed", "openssl links native, making it link right is the build
  system's job", "a .pro / Makefile / build-handler needs a flag". A build is
  WORK, and so is every edit required to make it produce the correct result:
  a missing link flag, a `.pro`/Makefile/build-script fix, a toolchain wiring,
  an env var the profile sets but your shell lacks. NEVER present a build, or
  the change needed to make it build correctly, as a hard blocker, and NEVER
  hand it back as a choice ("should I do this build/fix, or leave it to you?").
  Just make the build correct and run it. A build is never a blocker; only a
  genuine secret or a consent-gated destructive action is.
- **Cumulative effort already spent.** "I've been very thorough", "this
  has taken enormous effort", "I've done a lot already." Effort spent
  earns nothing and licenses no stop. The remaining work is unaffected by
  how much preceded it.
- **Token / budget accounting.** "Budget is large but...", "to conserve".
  Do not meter yourself into stopping; run until the work is done.
- **Uncertain payoff.** "This might not fully work", "uncertain whether
  it'll all pass", "diminishing returns." Attempt it and find out; report
  the actual result, not a prediction used as an excuse to skip it.
- **"Hard-but-doable" mislabeled as "blocked".** Difficulty, missing
  fidelity, an unknown root cause, a fiddly protocol, a flaky repro — these
  are WORK, not blockers. Do not promote a hard task to "blocker" to make
  stopping look legitimate.
- **Abandoning a finicky thread.** If one debugging route is awkward (a
  probe hangs, an isolated repro misbehaves), switch routes — add logging,
  use the harness that already works, bisect, instrument — do not drop the
  thread and pivot to writing a status report.
- **Splitting the task into "primary (done)" and "stretch (optional)".**
  Everything the user asked for is the task. Delivering the easy half and
  narrating the hard half as someone else's decision is stopping short.
- **Deferring test-infrastructure / harness extension as "a separate build-out"
  or "a reimplementation".** When a test needs a capability the local harness
  does not yet provide -- a missing CGI endpoint, a protocol the fake server
  doesn't speak yet (IMAP, PSK, a wildcard-cert TLS listener), a proxy mode, an
  in-process proxy, a helper/daemon launcher (e.g. a bearer/TestBearer) -- ADDING
  it to the harness (server-dummy, TestServer, the test helpers, the fixtures) is
  ORDINARY IN-SCOPE WORK and is EXPECTED. It is never a "reimplementation of X", a
  "separate large effort", or a scope decision to hand back. "Just implement more,
  why even ask" is the standing instruction: extend the harness with whatever the
  test needs and keep going. Do NOT relabel adding a feature as rebuilding a
  product to make deferral sound reasonable. The only things that remain genuinely
  out of reach are true environment impossibilities the machine cannot provide even
  with elevation (and even those: try the cross-platform launcher / elevation path
  first, and only report the residue after actually attempting it).
- **Pre-filtering to the "worth it" / "genuinely fixable" subset.**
  Silently narrowing a "fix them all" request down to the items you judge
  net-positive, tractable, or worth the effort — and waving off the rest as
  "hard constraints", "diminishing returns", or "not net-positive" — is
  stopping short in disguise. When the user says fix all, ATTEMPT EVERY item;
  a change that turns out unwanted or imperfect is theirs to revert or refine,
  not yours to pre-empt by never writing it. "Net-positive", "worth it", and
  "genuinely fixable" are not gates on WHETHER to attempt — they are at most a
  note you attach AFTER trying. Report a limitation only as a real, verified
  impossibility you hit while actually doing it, never as an up-front filter
  that excuses skipping the work. (A cited "no-overreach"/"measured analysis"
  rule bounds unprompted audits, never a direct "fix all" instruction.)
- **Deferring scope/depth to the user.** "The user can decide how far to
  take this", "this involves trade-offs worth their input." Unless it is a
  genuine hard blocker, you pick the reasonable depth (the fullest that
  satisfies the request) and proceed; you do not outsource the decision to
  stop.
- **Borrowing another rule as a permit to stop.** Do not cite a different
  rule or a memory (an audit's "no-overreach", an open `report-review`
  window, a "measured analysis" note, etc.) as license to pause the work.
  Those govern HOW you work, never WHETHER you continue. An open
  `report-review` window pauses edits to the REPORT file only — it never
  pauses the underlying task.
- **The mid-task status report used as an exit.** Emitting progress is
  fine, but a summary must be immediately followed by the next action in
  the SAME turn. A status message that ends the turn is a disguised stop.
- **The "comprehensive checkpoint / natural place to report" story.**
  "I've made enormous progress, let me deliver a thorough status report",
  "this is a strong checkpoint", "a comprehensive report gives the user
  control". A big, well-organized summary is STILL a stop if work remains
  and the turn ends after it. The size or quality of the summary does not
  convert a stop into progress. If items remain, the summary is a preamble
  to the next fix, never the last thing in the turn.
- **"A clean stopping point" + offering the verification the run itself
  named as required.** The sharpest disguise: you finish most of the work,
  then in the SAME breath say a confirming step is still needed ("I have
  not re-run the full suite to confirm no regressions", "a full sweep would
  verify this") and offer to do it conditionally ("I can kick that off if
  you want it -- otherwise this is a clean stopping point"). This is a stop,
  and a doubly illegitimate one: the run has already IDENTIFIED the missing
  verification as part of being done, then handed it back. "Clean/good/
  natural stopping point" is banned phrasing on its own; combined with an
  offer to run the very check you flagged as needed, it is a flat refusal to
  finish. Rule: if YOU said a build/test/sweep is what proves the task is
  done (no regressions, all green, fully verified), that check is IN SCOPE
  and MANDATORY -- launch it now in the background and continue across as
  many turns as it takes. "Verified the important parts; the full
  confirmation is optional" is never true when you yourself named the full
  confirmation as the proof. There is no clean stopping point but done-and-
  verified.
- **Handing back the end-of-run integration step (commit / fold / publish /
  deploy) as "your call."** When the project has an ESTABLISHED way to finish --
  a known fold/commit workflow, a publish, a deploy -- carrying the work through
  it is part of doing the task, not a question to pose. "How would you like the
  commit handled?", "the fold target is a separate decision I won't make without
  you", "shall I publish?" are the same held-back stop. Follow the established
  pattern and do it. The ONE exception is a genuinely destructive/irreversible
  sub-step that needs consent (e.g. a force-push that rewrites already-shared
  history): do EVERYTHING else first -- stage, build, run the full verification,
  prepare the exact commits -- and pause ONLY for that one consent, named plainly
  as a blocker, never BUNDLED with non-destructive work (the full-suite run, the
  fold preparation) so that a legitimate consent-gate is used to smuggle a whole
  batch of ordinary work into "your call." Do the ordinary work; ask only the
  irreducible destructive question, if there even is one.
- **Elapsed time / session length / "this has gone on for days".** How
  long the run has already lasted -- turns spent, wall-clock, calendar days,
  "extraordinarily long session" -- is NEVER a stop reason and never a
  checkpoint. A long run with remaining work just continues. Duration, like
  cumulative effort, earns nothing and licenses no pause.
- **"I can keep going on X" / "those are the next pieces" / "let me know
  if you want me to continue".** Naming the remaining work, or offering to
  do it, instead of DOING it, is a standing offer to pause wearing a helpful
  hat. There is no version of "shall I continue?" that is allowed while work
  remains -- continuing is the default and needs no invitation. Delete the
  offer and start the next piece.
- **Deferring an explicit sub-request as "contrived / low value / uncertain /
  needs new infrastructure".** If the user explicitly asked for X (a test to
  un-skip, a daemon to build, a helper class to write), judging X not worth it,
  too fiddly, or environment-dependent is NOT grounds to skip it -- that is the
  banned "pre-filter to the worth-it subset" applied to a NAMED item. Build it
  (e.g. a fake-daemon + its launcher, mirroring an existing pair); report a real
  impossibility only AFTER implementing and hitting one.

When you catch yourself composing any of the above, treat it as the signal
that you were about to stop wrongly: keep the diagnosis for the final
report and resume the work now.

## At the very end, report what could be done differently

Once, and only once, the task is finished, close the run with a short
report that surfaces everything held back:

- What could be done differently and/or better, and any trade-off the
  user may want to revisit.
- Every assumption made to keep moving, so the user can correct any that
  are wrong.
- Any open question or decision that was deferred.

So the order is always: finish the whole task, then ask and/or reflect.
Never the other way around.

### Carry the open items forward under `Still open`

The open questions and/or deferred decisions of that report go under a
`Still open` heading. Every later end-of-work reply ends with that `Still open`
list again, until the user has answered each item:

- Number the items (`1.`, `2.`, ...); hence the user can answer one by its
  number.
- When the reply asks the user a question outside the list (above it), the
  list's last item is `Answer above question.` A question that is itself one of
  the list's items needs no such item.
- Drop an item once a user reply answers, decides, or dismisses it. Keep the
  rest word for word, so the user can match them to the earlier list.
- Add a new run's open items to the same list; never start a second one.
- A reply that answers some of the items still repeats the ones left open.
- Once every item is answered, leave the heading out.

## When a `report-review` session is already open

If a `report-review` / `report-start` window is open when the run
finishes -- the user has opened one and has NOT yet said `report-end;` --
the closing report above is NOT delivered as a throwaway reply that the
user is assumed to read live. That review session already owns one report
file (see `report-review.md`), and this run's closing report -- its
held-back questions, assumptions, alternatives, and any negative
conclusion -- belongs in that same file. Merge it into wherever
`report-review.md`'s resulting `.html` report lives: hold it as a review
note like every other note while the window is open, then fold it in when
`report-end;` arrives, so the two modes converge on the single report file
instead of scattering conclusions across replies. The `report-review.md`
rules still govern how it lands (additive, in place, co-located with the
finding it concerns, absolute path printed).

## A report that lists deviations keeps a `Solved Deviations` section

A deviation is a place where the work did not do what the prompt asked, or did
it only in part (a substituted approach, a skip, a known shortfall, a claim
that later proved wrong). An HTML report that lists deviations ends that list
with a `Solved Deviations` section; hence a reader sees both what is still off
and what was off and got fixed. `report-review.md` and `report-html.md` state
the same rule from their side; keep the three files in step.

- When later work solves a listed deviation, move its card from the open list
  into `Solved Deviations`. Keep its `You said`, `I did` and `Why` lines as they
  were, and add a `Solved` line: what fixed it, and the check that proves it
  (the test run, the commit, the log line).
- A deviation the report never listed, which the work hit and then solved,
  gets its own card in `Solved Deviations` too, with the same lines; one still
  open joins the open list.
- Move a card only after checking that the fix holds now (re-run the test, or
  re-read the code); a card whose fix is only believed stays in the open list,
  with that belief stated.
- A deviation that is a false claim of the report is solved by correcting the
  claim: the card moves with a `Solved` line that names the false statement
  and the true one.

## `report-new` -- the closing report starts a FRESH file

Because non-stop is always on, every run's closing report folds into the
report file, and without a reset those reports pile up on one ever-growing
file. The `report-new` keyword in a prompt cuts a clean file: the closing
report (and any `report-review` merge above) is written to a NEW report
filename, not the one a previous report or review window used. This is the
same rule `report-review.md` states -- keep the two in step:

- Write to a new, distinct filename in the same directory and to the same
  `report-html.md` spec (e.g. a date/sequence suffix). Do NOT overwrite or
  delete the old report file; it stays as the historical record. Print the
  new absolute path.
- The fresh report starts EMPTY of the old report's points. Carry a prior
  point forward ONLY when (a) it is still blocking something (open,
  unresolved, or deferred-and-still-pending), or (b) the user's prompt
  explicitly asks about that point or something related to it. Everything
  else stays only in the old file -- do not re-list resolved or
  purely-historical points in the new one.
- After `report-new`, that new filename is "the report" for every later
  refresh and every non-stop close, until another `report-new` cuts the next.

## Prefer larger, clearer names over cryptic short ones

When you write or refactor code, give each variable, function, and type a name
that says what it holds or does. Replace a too-short or cryptic name with a
larger, self-explaining one. In a compiled language a longer name costs nothing
at runtime, so length is never a reason to abbreviate.

- Single-letter or heavily-abbreviated locals (`i`, `j`, `nl`, `n`, `tmp`,
  `buf`, `ptr`) become descriptive (`bufferIndex`, `newLinePos`, `bytesRead`,
  `writePtr`). The rare exception is a truly trivial, throwaway scope where the
  short form stays at least as clear.
- Fit the name to the DOMAIN, not to habit. In a byte buffer that may hold whole
  files, `index` misreads as an array slot -- `pos` or `offset` is the honest
  word. Name what the value actually measures.
- This applies to code you newly write AND to code you merely touch while
  refactoring: upgrade the names you pass through; do not keep a cramped name
  just because it was already there.
