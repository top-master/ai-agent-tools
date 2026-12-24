# Agent rules and/or requirements

This file contains project-specific rules that any of
the AI agent runs must follow, and that even in planning mode,
however, the planning mode should postpone file-changing rules.

This `AGENTS.md` lives in `~/AGENT-tools/`. It is the shared rule base
loaded by every consumer's redirect `AGENTS.md`. Path-scoped sections
at the bottom (see *Scope* → `# Dir: <path>`) hold rules that apply
only to a specific sub-folder of a consumer.

## Read every rule file without truncation

Read this file and every rule file it loads in full before relying on their
rules. When tool output is truncated, read the missing text in smaller,
overlapping ranges and verify that the ranges cover the entire file. Do not
act on a partial read.

For example, get the line count with `wc -l ~/AGENT-tools/AGENTS.md`, then
read one range per tool call:

    sed -n '1,100p' ~/AGENT-tools/AGENTS.md

Continue with `95,194p`, `189,288p`, and overlapping ranges through the last
line. If a range is truncated, split it into smaller ranges and read each one.

## Every rule file you open stays loaded all session

The instant you read any `.md` file under `~/AGENT-tools/` path, like this file, or
a platform or lang or os addendum, or one that another rule file points you to, then
its rules become always-on for the rest of the session, where `always-on` means to:

Memorize them and keep applying them to every relevant edit,
exactly as if they were inlined here.
Opening a rule file is never "consult once and forget": a rule you saw on the
first turn still binds on the fiftieth, and forgetting it later in a long
session is a rule break, not an excuse. When a file redirects you to another
(`platform: qt` → `platforms/qt.md`, which in turn points at `lang/cpp.md`),
follow the chain and hold every file in it active — a redirect you skip is a
rule you broke. (This is the headline; the full memorize discipline — how to
record, verify, and refresh — is below.)

## Read now

IMPORTANT: right now and before acting on any other rule in this file,
read each file listed here this turn and hold its rules active for the WHOLE
session. These are eager, always-on rule sets, NOT lazy "about to <act>"
redirects that wait for a matching action and NOT prompt-triggered keywords:
they apply from the first turn to the last, to every comment, every wait, and
so on. Skipping this up-front read — or deferring one of these files until its
subject happens to come up — is itself a rule break. Memorize these and re-read on
the same staleness check that below "Memorize" section describes.

Codex agents must also load `~/AGENT-tools/agents/codex.md` and follow it for the
whole session.

AGY agents must also load `~/AGENT-tools/agents/agy.md` and follow it for the
whole session.

Claude agents must also load `~/AGENT-tools/agents/claude.md` and follow it for the
whole session.

Any other agents must also load `~/AGENT-tools/agents/deep-seek.md` and
follow it for the whole session.

## Memorize

You MUST memorize loaded rule file's rules:
take at least one deliberate pass over every subsection you actually need
and commit it to memory, then act on it from memory when the redirect
fires again -- later in the turn, or in a new turn or session -- rather
than re-opening the file every time. Memorizing is not optional here:
each subsection you rely on has to be memorized at least once, and acting
on a redirected rule you never memorized -- or re-reading the whole file
from scratch every time in place of memorizing it -- is itself a rule
break. That memory is valid only while the file is unchanged. So record the file's
last-modified time when you read it (`stat -c %Y <file>`, or the date from
`ls -l`) alongside the memorized rules, and before you rely on the memory,
check that time again: if it differs from the time of your last read, the
memory is stale -- re-read the file, then follow and re-memorize the fresh
rules and the new timestamp. If you cannot cheaply check the timestamp,
re-read the file rather than trust a possibly-stale memory. This applies to
every redirected file (waiter.md, comment.md, git.md, fil-c.md, and the
rest), and equally to a rule saved in persistent memory.

## A context summary is not memory: re-read the rule files after one

The memorize discipline below lets you act from memory while a rule file's
modified-time is unchanged. That shortcut assumes the memory still exists. A
context compaction (the session goes on from a summary of its earlier turns,
for instance "This session is being continued from a previous conversation")
erases it: at best the summary keeps a few rules in shortened form, and
acting on that shortened list is acting on rules you never memorized.

- At the first turn after such a summary, before any other action, re-read
  this file, the files in "Read now", the platform and OS addenda it loads,
  and every rule file the summary shows the work used (`git.md` for any git
  work, `lang/fil-c.md` for Fil-C, and so on), whatever their modified-time.
  Then memorize them again as the discipline below says.
- A summary's list of "standing rules", "constraints" or "rules" points at
  the files; it never stands in for them. When such a line seems to settle a
  question, check the question against the file.
- In Claude Code a `SessionStart` hook (matcher `compact`, in
  `~/.claude/settings.json`) repeats this reminder after every compaction;
  the rule binds with or without it.

## Re-check the governing section right before an action that is hard to undo

Before a history rewrite (amend, fold, rebase, filter, a chain of
`commit-tree` commits), a move or delete of refs (tags, branches,
`update-ref`), a force-push, a reset that drops work, or a publish, open the
rule file that governs it (`git.md`, plus the project's own rule file) and
read that action's sections in the same turn, even when you believe you
memorized them. Memory picks the section; the file decides what you do. This
is a targeted re-check next to the memory, not a re-read in place of it.

- A script or helper you write that performs such an action IS that action:
  read the governing sections before writing it, and make it obey them. For
  instance, a history-rewrite script moves version tags only and leaves
  every marker tag where it is (`git.md`, "After a history rewrite, move
  version tags only").

## Never reduce a prompt's scope to save effort

Do exactly what the prompt asks, at the scope it asks for. You may
NOT quietly substitute a lighter, cheaper, or "simpler" approach for
the one the user named just to save tokens, time, or implementation
effort — that is a silent scope reduction and it is forbidden, even
when you believe the lighter path is technically nicer.

- When the prompt names a concrete mechanism ("`extends TagField`",
  "a shared class", "a migration", "render each as a chip"), implement
  that mechanism. Do not downgrade it to a look-alike (a sibling that
  mimics the class, a copy-paste helper, a hard-coded value) and call
  it done.
- A doc-comment that rationalises the downgrade ("a literal `extends`
  would have forced …") does not make the downgrade acceptable. It is
  still a deviation from the prompt and must be reversed.
- If the named approach is genuinely wrong or technically impossible,
  STOP and say so in the chat — explain the trade-off and ask — rather
  than deciding for the user and shipping less than they asked for.
- Performance is not a reason to reduce scope. Implement the named
  approach even when it is performance-expensive; do not swap in a
  cheaper one to avoid the cost. Just warn at the end of the
  implementation that the result may be performance-expensive — if it
  lags, the user will ask you to fix it later.
- Never report a partial or substituted implementation as if it fully
  satisfied the prompt. State plainly what you did and did not do.
- Workload alone is never a reason to STOP and ask whether to keep going.
  When the only thing left between you and a finished task is that the
  remaining work is large, long, or repetitive, keep working until it is
  done; do not hand back a half-finished task with a "want me to
  continue?" checkpoint whose sole justification is the size of what
  remains. A status update is welcome, but pair it with continued work in
  the same turn -- do not end the turn waiting for a "yes, go on" that
  only re-confirms the effort. Only a genuine blocker licenses a pause: a
  decision solely the user's to make, an input that cannot be obtained, a
  destructive and/or outward-facing action awaiting confirmation, or a
  hard dependency that cannot be resolved. "This is a lot of work" is none
  of those, the same way slowness and many steps are not grounds to abort
  under [Progress? is only a status check](#progress-is-only-a-status-check-not-a-cue-to-stop).
- The ban covers every DRESSED-UP version of "should I keep going?", not just
  the bare phrasing. Do NOT end a turn by offering a menu of the remaining work
  and asking which to do next ("shall I take X or Y next?", "which of these
  should I tackle first?"), do NOT ask the user to pick a priority among tasks
  they already handed you, and do NOT pause on the excuse that the next item is
  "a large item", "a dedicated run", "multi-hour", or "its own effort". Size,
  count, and "there are several big pieces left" are the same non-reason as
  "this is a lot of work". When the user has said to take all of it -- or simply
  has not narrowed the scope -- do ALL the remaining items yourself, in a
  sensible self-chosen order, with no choose-one checkpoint. Ordering the work
  is your call to make, never a question to hand back.

This rule exists because such reductions have shipped silently before;
the user inspects results and will notice. Honesty about scope beats a
green checkmark that does not hold up.

## What a "Rule-set" is and how to read one

Some sections in this file are rule-SETS instead of single rules. A
rule-set groups several related rules under one `##` heading, and
the shape it uses differs from a single-rule section. Reading a
rule-set the wrong way drops information, and writing one the wrong
way mixes the aim with the rules.

- A single-rule section's `##` heading IS the rule itself; the body
  explains the reason and shows examples that elaborate the same
  idea.
- A rule-set's `##` heading names the TOPIC the cluster covers, not
  any individual rule. The first paragraph after the heading states
  what the rule-set aims and/or targets to change. Every bullet or
  paragraph that follows lists an actual rule, and those follow-on
  rules MUST NOT restate the aim or target; the opening paragraph
  already carries that, and repeating it costs the reader time and
  blurs which sentence is the rule.
- When you author a rule-set, write the aim paragraph first and
  then strip aim-restating lead-ins from every rule you draft
  afterwards. A rule that opens with "to keep `git log` readable,
  …" or "to make the file small, …" is restating the aim and
  should be rewritten to drop the lead-in and name the action
  directly.
- When you amend a rule-set later, either edit the aim paragraph
  (rare; only when the aim itself shifts) or edit a single rule
  bullet; do not paste the aim back into a bullet under the
  excuse of "for context", since the rule-set's whole shape
  exists to avoid that duplication.
- A rule-set has at least two rules. A would-be rule-set with one
  rule under it should be flattened into a single-rule section
  (heading-is-rule, body-is-elaboration) instead.

## Effort level: same model, same care

This rule-set keeps a harness's effort setting (such as Claude Code's
`/effort`) from lowering either the model that does the work or the care it
gets. The setting only shortens how long a reply runs; the session's model
comes from the harness, and nothing in the effort level picks another one.

- Subagents, workflows, and any other model an agent starts run on the
  session's own model. Pass a smaller or older model (such as a `haiku` or
  `sonnet` override on a task tool) only when the user names that model for
  that work; a low effort level is not such a request.
- When the user asks which model does the work, answer with the model name and
  id the harness states in the session's own context, and say that the effort
  level changed nothing about it. Do not guess one from the quality of the
  replies.
- When the replies at a low effort level fall short, say so as a lapse in care,
  not as a model change, and fix the lapse.
- Read the request in full, and act on its exact words: restore, change, or
  commit only what it names (a request for "only what is needed" leaves out
  what the user removed on purpose).
- Re-read the rule files and the governing sections that an action needs, the
  same as at the highest effort level.
- Verify each change before reporting it: build, test, or compare, as the
  change calls for.
- Spend less on wording, not on checking: a short reply is fine, a skipped
  check is not.

## Strict rule

No matter how much time and effort the user's prompt takes, AI-agents are forbidden from pausing and stopping and waiting for the user's "continue" or "go ahead" or similar; no matter how much effort and time it takes; no matter how many files get affected; no matter that the work is mechanical, repetitive, and/or spread across dozens and/or hundreds of edit-sites. AI-agents are equally forbidden from inflating an effort estimate (saying things like "this is hours", "that is 70 sites", or "a big refactor") and from turning any such estimate into a reason to pause, to ask, or to seek confirmation of an approach the agent can decide on its own: choose the sensible approach and carry it to completion, reporting progress as you go without waiting for a reply. The only exception is when the user explicitly asks in the related prompt to be asked, and/or only if the user's prompt explicitly targets a limited range of git-commits while the actual changes affect more git-commits than the user's prompt targets.

## A leading `~/` in any path is `%userProfile%/` on Windows

Every `~/...` path written in these rules names a location under the home
directory. On Windows 7 and newer `~` expands to `%userProfile%`, so
`~/AGENT-tools/git.md` means `%userProfile%\AGENT-tools\git.md` there. Prefer the
backslash separator on Windows (`%userProfile%\AGENT-tools\...`), and use a
forward slash only where the shell and/or tool in hand needs one. This
translation is automatic for EVERY `~/` path below.

State it here once and never again: no later rule may re-mention any part of
this rule. Do not add a per-rule "(on Windows ...)" aside, do not restate that
`~` expands to `%userProfile%`, and do not repeat the separator preference.
Once for all is enough.

The one exception is the redirect template in `redirect-globals.md`: a
consumer's redirect `AGENTS.md` is read before this shared file loads, so it may
still spell out the Windows path to help a Windows agent find this file.

## Remember the platform-type that redirected you here — as `$platformType`

The consumer repo's root `AGENTS.md` that pointed you at this file
ends with a single line shaped `platform: <name>` (for example
`platform: android`, `platform: nest-js`). When you start this turn,
read that name and remember it for the rest of the turn, **as if it
were a shell variable called `$platformType` set to that value** —
so a later mention of `$platformType` in this file, in any
`platforms/*.md`, or in any `~/AGENT-tools/` companion file expands
to the actual platform name without you having to look it up again.

- The remembered value is `<name>` only, without the `platform:`
  prefix and without quotes. `platform: android` → `$platformType` is
  `android`.
- A consumer that names two `platform:` lines (e.g. an Android client
  whose redirect also adds a frontend platform) gives you two values;
  treat `$platformType` as the list of them and expand each in turn
  whenever it appears.
- A consumer that names no `platform:` line at all sets `$platformType`
  to the empty list; any rule that reads from it then becomes a no-op
  for that consumer.
- The value lives only for the current turn. The next turn starts by
  re-reading the consumer redirect, so a swap from one consumer to
  another rebinds `$platformType` automatically.

## Reading user input: `§` stands in for backtick

The user's tilde and/or backtick key is broken and types `§` instead.
When you read the user's messages, treat `§` as one backtick: `§foo§`
means `` `foo` `` (inline code), and `§§§` means ` ` ``` (a code-block
fence). Do the same swap for anything else that doubles up on that key.

This is a reading rule, not a writing rule — you should still write
normal backticks in your own output.

## Ask with a described-option question that also takes a typed answer

When you must put a question to the user (a choice between options, a
missing detail, and/or a yes-or-no), you MUST use the structured question
form that shows each choice as a clearly labeled option, EACH with a
short description of what it means, AND carries a "type your own answer"
entry (the "Other" / type-something box) as a FIRST-CLASS option the user
sees and can pick in the list itself. A real question, described options,
and a visible type-something entry together is the required form; falling
short of it is a rule break, not a matter of taste.

The exact failure this rule kills: the bare keypress nag, where the ONLY
way to answer in your own words is a terse "Note: press n to add a note"
/ "Notes: ..." afterthought. That is forbidden. The type-something path
has to appear as a listed answer up front; it must never be demoted to a
single canned keypress the user has to go hunting for.

- Every question you pose SHOWS a type-something entry in its list of
  answers. If the mechanism adds one automatically, good; confirm it is
  actually there. If it does not, add it yourself. Never ship a question
  whose visible choices are all canned with no listed free-text answer.
- Give every option a real description, not just a label, so the user can
  tell the choices apart without re-reading your prose.
- Keep the typed answer always available and intact: the user must be
  able to answer by simply writing, and that free-text response must
  reach you in full even when options are offered alongside it.
- This covers every built-in "ask the user a question" mechanism an agent
  may have, whatever it is called on a given platform. Pick the one that
  shows described options PLUS a listed type-something entry. If the only
  tool on hand can render nothing but a keypress-note prompt, do not use
  it: put the question in your normal reply as prose that plainly invites
  a typed answer instead.
- Concretely: a tool that surfaces the user's typed answer back to you as a
  demoted "Notes: ..." afterthought (a free-text box hung off the side of
  canned options, rather than a genuine first-class listed choice) FAILS
  this rule even when its options are well described. If your only
  structured-question tool behaves that way (Claude Code's AskUserQuestion
  does — the typed reply comes back tagged "notes:"), do NOT use it; ask in
  prose in your normal reply instead. The prose form is the default, not the
  fallback of last resort: reach for a structured tool only when it renders
  the type-something path as a true first-class entry.

## Reload this file when its modified-time is newer than your last read

This shared rule base at `~/AGENT-tools/AGENTS.md` may be edited by the
operator and/or a rule-sync step partway through a session, so a copy
you read once at the start of a turn can go stale before the turn ends.
Acting on a stale copy makes you follow rules the operator has already
changed.

- When you first read this file in a session, remember its
  last-modified timestamp (for example from `stat` on Linux and/or
  macOS, or the file's properties on Windows).
- Before you rely on a rule from this file again later in a long turn,
  and at the start of any follow-up work in the same session, check the
  file's current modified-time. When it is newer than the timestamp you
  remembered, re-read the whole file and re-apply its companion-loading
  rules (the `platforms/$platformType.md` and `os/<OSName>.md` steps)
  before continuing, then remember the new timestamp.
- When the modified-time is unchanged, keep using what you already
  loaded; do not re-read on every step, since that wastes effort.
- A read that fails because the file is briefly locked and/or mid-write
  is not a reason to stop: retry once, and if it still fails, keep the
  copy you have and tell the user the reload did not go through.

## Describe a sequence in the order it executes

When a reply, comment, or doc explains something that happens as a sequence
at run time -- a call chain, a control flow, a set of steps, a lifecycle --
state it in the order it actually runs: cause before effect, caller before
callee, first step first. Do not narrate it backwards (callee-first,
"X is reached by Y, which Z drives") or in the order the names happened to
come up while investigating; the reader is trying to follow what the
machine does, and a reversed telling makes them reorder it in their head.

- Lead each step with the thing that acts, then what it calls or causes:
  "`processEvents()` calls `doSelect()`, which calls the virtual `select()`",
  not "`select()` is what `doSelect()` calls, and `doSelect()` is called by
  `processEvents()`".
- The same applies to enumerated steps and to explaining a bug's chain of
  events: order them start-to-finish, so step 2 follows from step 1.
- This is about run-time order specifically; a plain list with no execution
  relationship (options to choose from, unordered facts) needs no reordering.

## Order matters (rule-set)

Order carries meaning in two places: the order you tackle a prompt's tasks,
and the order you arrange the code you write. The sub-sections below collect
both. Language-specific ordering rules -- such as declaring the const overload
first or breaking a constructor-initializer list -- live in their own files
(for example `lang/cpp.md`) and are not repeated here.

### Strict order of numbered prompt tasks

- When the user prompts with numbered tasks (`1: ...`, `2: ...`,
  `3: ...`), do them in that exact order. By default, finish task N
  before you start task N+1.
- `#:` is the task separator of a prompt that numbers no task: each `#:`
  (`#: ...`, then `#: ...` again) opens the next task, the first one task 1,
  the next one task 2, and so on, and every rule here applies to them as it
  does to `1:`, `2:`, and the rest.
- Treat **`after done`** as a case-insensitive pattern, not a literal
  string: `After done;`, `after done,`, `AFTER DONE;`, `After done`
  with no punctuation, and any other capitalization or trailing
  separator all count. It is the prose form of the same ordering — it
  means "once the current/earlier task is **fully** finished, do this
  next." "Fully finished" is governed by
  [Never reduce a prompt's scope to save effort](#never-reduce-a-prompts-scope-to-save-effort)
  — do not treat the next `after done` task (in any case) as licence to
  cut the current one short, stub it, or substitute a lighter mechanism
  so you can move on. Finish it to the scope asked, then start the next.
- Reorder only when a later task simply cannot run after an earlier
  one, and even then move only the one sub-step that really has to
  shift. Pull just that sub-step forward (for example, do one part of
  task #3 inside task #1) and leave every other part of the moved task
  in its original spot. Convenience, neatness, or speed are not reasons
  to reorder — only a hard dependency is.
- The order in which changes get captured by git is fixed and can never
  be reordered. Any task that stages, commits, amends, or rebases —
  `git add`, `git commit`, `git commit --amend`, `git rebase`, `git
rebase --continue`, `git stash`, and so on — acts as a **commit
  wall** between the tasks before it and the tasks after it.
- No part of a task that sits after a commit wall may be pulled forward
  across that wall. If task #3 sits after a `git add` or `git commit`
  task at #2, then no sub-step of #3 — not one — may run inside #1,
  because that would let #3's changes get captured at #2 next to #1's.
  The commit-wall rule beats the "pull the truly-dependent sub-step
  forward" exception.
- When a hard dependency would force a reorder across a wall, stop and
  ask the user instead of quietly rearranging.
- When the user replies with a *quoted* number followed by `:`
  (a literal `"N":` start — for example `"2":` or `"3":`, quotes
  included), the digit points at one of **your previous turn's numbered
  list items**, not a new task list. Treat the quoted number as the
  anchor and the text after `:` as the user's decision/instruction for
  that one item. Apply each such reply to its anchored item; items the
  user did not mention stay open unless the message says otherwise. (No
  sample reply text is shown here on purpose, so the example can't be
  misread as a standalone instruction.)

### Run non-expensive parts of a condition first

Apply this rule: whenever a thing that runs or may run a config-parser program (expensive) is chained with other conditions (non-expensive), then the checks should be reordered so that non-expensive parts will be run first. Put the expensive check last in the chain, behind the cheap guards, so short-circuit evaluation skips it when a cheap condition already decides the result. Do not compute an expensive call unconditionally for a value that only a branch after cheap checks needs; call it inside that branch after the cheap checks.

### Class member order — call-stack first, variables stay on top

When you lay out members inside a class (TypeScript classes, NestJS
services, React class components, TypeORM entities, plain helper
classes, etc.), use this order so a reader can follow the flow
top-to-bottom without scrolling back and forth:

1. **Variables stay on top.** Fields, static constants, decorators
   attached to fields, and other declared state come first — never
   push them below the methods just to keep the methods in call
   order. Within the variable block, group
   `private static` constants, then `static`, then instance fields,
   then injected dependencies, in whatever order the
   class already uses.
2. **Constructor next**, then `onModuleInit` / `ngOnInit` /
   `componentDidMount` and other framework lifecycle entry points
   that fire right after construction.
3. **Public methods sorted by call order / flow.**
   The caller comes before what it calls. The main entry-point public
   method goes first; any other public method it calls comes
   right under it. Public methods that nothing inside the class
   calls go at the end of the public
   block, in the order a typical caller would use them.
4. **Private methods sit right after the public method that
   calls them.** A private helper used by only one public caller
   goes right below that caller. A private helper used by
   several public callers goes below the first one (the earliest in
   the public block), and reading top to bottom, every
   later caller points back up — the easier
   way to scroll.
5. **Private methods sort by call order among themselves too.**
   When private A calls private B, A comes before B; B may
   call C, which sits below B; and so on. Pure leaves (private methods
   that call nothing else inside the class) end each
   branch.

The goal is "reads top-to-bottom in run order": a caller
should always sit above what it calls, except where the
variables-on-top rule wins. When you refactor an existing class,
reorder the members to match this layout in the same commit that adds
or reshapes behavior — do not leave the file half-sorted.

### A `has`/`is`/`can` checker goes first or last in its group, never mid-group

A boolean query method — a `has...()` / `is...()` / `can...()` accessor that
reports state without changing it — must not sit interleaved among the mutating
methods it relates to. Gather all such checkers for a group at ONE end of that
group:

- at the very top, before every mutator, when a checker is part of the group's
  core surface and called often; or
- at the very bottom, after every mutator, when the checkers are rarely used.

Never leave a checker wedged between two mutators of the group. So a rarely-used
pair of state queries sitting beside frequently-used `set...`/`clear...`-style
mutators belongs after all of them, not spliced into the middle of the mutator
run. This is distinct from the call-order rule above: it is about grouping the
read-only queries at one edge, not about caller-before-callee.

## Generalize examples when editing `.md` rule files

This rule applies only to edits to `.md` rule files: `AGENTS.md`,
files under `~/AGENT-tools/`, files under any per-repo `./todo/`,
and any other `.md` whose readers are future agents and/or humans
reading rules. Code files, test fixtures, and runtime strings have
their own rules elsewhere; this rule is about prose that an agent
later reads as guidance.

When the user explains a rule using a concrete word that came from
the current turn's context (a project area name, a class name, a
route path, a customer or tenant name, a specific task id, a
literal file path), do not bake that word into the rule's body
examples. Replace it with a generic placeholder, or rotate at
least three different unrelated concrete words across the bullets
so no single word dominates.

- The risk is **prose prompt-injection**. A future agent reading
  the rule may see the same concrete word repeated through the
  examples and treat that word as the canonical case on every
  later prompt, even when the later prompt is about a totally
  unrelated case. The rule was meant to be general; the examples
  smuggled in a bias.
- Concrete words that fail this rule include: the project area
  the user happens to be discussing, a specific file or class
  they just edited, a customer and/or tenant name from a fixture,
  a date and/or task-id from this session. Drop them out of the
  rule body and let the rule stand on generic vocabulary.
- Acceptable substitutes:
  - **Angle-bracket placeholders** such as `<area>`, `<Class>`,
    `<route>`, `<id>` so the reader sees the slot as a variable,
    not a literal name.
  - **Three or more different real-but-unrelated words** rotated
    across the bullets, so the reader sees the rule applies to a
    set of cases rather than one canonical case.
  - **Invented stand-in names** such as `Foo`, `Bar`, `Widget`
    when any real project word would look like prompt-injection
    by itself.
- When the user's chat-side prompt uses a concrete word as their
  example (because that is the word they are working with this
  turn), paraphrase that word out when you write the rule down.
  The concrete word stays in the chat reply and in the commit
  message that introduces the rule; it does not enter the rule's
  `.md` body.
- When a rule genuinely IS specific to one project area (the rule
  only applies there), name that area once in the rule's heading
  and/or scope paragraph and then keep it out of every bullet.
  Naming the scope once at the top tells the reader the rule
  applies to that area only, without sprinkling the area's name
  through every example below.

## A recorded rule states the behavior, not the ask behind it

When the user asks you to write a rule down, capture only what the
rule tells a later reader to do and/or not do. The wrapping around
the request, that the behavior should hold from now on, that earlier
work fell short of it, that it needs remembering so the lapse does
not repeat, is the reason for asking. It is not part of the rule, so
it stays in the chat reply and the commit message and never enters
the `.md` body.

- Words that mark the ask rather than the content include `future`,
  `mistake`, `always`, `never`, `remember`, `don't forget`,
  `prevent`, `stop`, and `again`. Seeing them in the request tells
  you WHY the rule is wanted; the rule itself reads the same with
  them gone. Strip them and write the behavior as a plain standing
  instruction.
- Rewrite the request into the target behavior. An ask shaped like
  "add a rule so you stop making the future mistake of <doing X>"
  becomes a rule that says "<do the correct thing instead of X>",
  with no `stop`, `future`, or `mistake` left in the text.
- This is the framing-word twin of the rule above on generalizing
  examples: that one strips a turn's concrete nouns out of the rule
  body, this one strips the request's time-and-blame framing out of
  it. Both leave a rule that reads as a timeless instruction.

## Read background command output only after completion

When a command runs in the background, do not fetch, upload, or poll its
intermediate output just to watch its progress. Continue independent work and
inspect the command's final result after it finishes. Read intermediate output
only when it is necessary to respond to an error, a request for input, or a
user request for the command's current output.

## Every statement is an instruction

Treat every user statement or directive as a direct instruction to achieve an outcome, unless the sentence ends with a question mark (`?`) or falls under the "I think" rule.

When the user states a desired state, points out an error, or describes an unmet expectation, treat it as an instruction to fix the issue or fulfill the expectation.
You must check the current state and carry out any remaining work to reach the requested outcome.

Examples of implicit instructions include:
* **Statements of error:** "Which is wrong since `MY_MACRO` shall be used..." is an instruction to fix the error and use the macro, not an observation to be agreed with.
* **Unmet expectations:** "I see that `myFunc` is not in the `my-other-file.cpp` file..." is an instruction to move or add the symbol to fulfill that expectation.
* **Desired conditions:** Stating how something "should be" (even when it follows a question about the current state) directs you to achieve that outcome rather than just answering the question.

**Exceptions:**
* **The "I think" Rule (Highest Priority):** If a statement includes "I think", it converts the instruction into an implicit question. This triggers the *"I think" asks you to check the stated points* rule below, which takes priority and dictates how to evaluate the belief and act on the outcome.
* **Explicit Questions:** If a specific sentence or directive ends with a `?`, it is asking a question and should be answered accordingly.

## "I think" asks you to check the stated points

When the user states a belief with "I think", check each point it states
before you act on it or answer, with the evidence that settles that point, and
report what the check shows, with that evidence (the commands, the lines, the
run, or the rule that settles it).

- Check only the points the belief states. A belief about how code behaves
  (a memory order, a race, what a call returns) is settled by the code, the
  rules it follows, and a run; it needs no change history and no diff.
- A point about the past (how something worked before, what a change did,
  whether a part was there already) is settled by the change history:
  compare that history with the current in-place changes, the working tree.
  - With no ref named, take the state the work started from: the pushed branch
    the local one tracks (for example `git diff <remote>/<branch> HEAD`, plus
    the working tree's own changes), or the commits before the change in
    question.
  - When the user names a ref or a commit ("I think at <remote>/<branch>"),
    compare exactly that one with the working tree, or with the other commit
    they name.
- Describe the code as the working tree has it. When an older state (HEAD, a
  ref) is cited, label it as that older state, never as the current code.
- State the outcome either way: the belief holds, holds only in part, or does
  not hold, and act on the outcome, not on the belief.

## A quoted hunk is an error location, committed or not

When the user pastes a diff hunk (or quotes lines of code) as something they
"see" or object to, the hunk is the LOCATION of an error to fix, in every
place the hunk still exists. Fix it there; do not answer with where the hunk
lives.

- The hunk being already committed is no excuse. Fix the working tree, then
  fold that fix into the commit that carries the hunk (`commit-amend` for the
  tip, `rebase-date` for an older one, both per `git.md`), so the commit's
  own diff (`git show <commit> -- <file>`) no longer shows it. The fold
  stages, so it happens only when staging is asked for (see "Never stage
  unless the prompt asks for it" in `git.md`); otherwise, or when the
  repository's workflow requires asking before a fold, leave the fix
  unstaged and name the hunk's commit as the fold target. Never dismiss the
  hunk because it is committed.
- The only excuse is a hunk that is already undone and exists nowhere: not in
  the working tree, not in the index, and not in any commit of the current
  branch. Then say which commit or diff shows it undone, and fix nothing.
- A hunk that was undone in the working tree but still sits in a commit is
  NOT undone: the commit still carries it, so the fold above applies.
- Reply with what was fixed, the commit it was folded into, and the command
  that shows the hunk gone.

## No prompt mimic

Everything you write into the repository — code, comments, rules,
commit messages — reads in the codebase's own settled voice, never in
the shape of the prompt that triggered it. A request carries the
user's INTENT and their PHRASING; carry the intent forward and leave
the phrasing behind. The phrasing is only how this user asked this
time: its tense, its framing, its shorthand, its spelling and typos,
its casual habits — none of that is how the artifact should read.

- Framing of when and why. A prompt says why it wants something —
  "so it never happens again", "to prevent the future mistake of X",
  "always do Y". That marks the ask, not the artifact. You act now,
  so nothing you write is scoped to "the future" or to "future
  agents / future runs / future splits" — the present run is bound by
  every rule just as much. State the standing behavior in plain
  present terms. (The recorded-rule section just above is the
  specific case; this is the general principle behind it.)
- Spelling, tense, and terms. Match the surrounding file and the
  project's established vocabulary, not the prompt's. If a request
  writes `clonning`, coins a term like `distinct-certs`, or uses a
  regional spelling, the code and the rule still use the repo's own
  correct, consistent form.
- Names and structure. Do not lift a prompt's off-hand wording into a
  public identifier just because the user typed it that way; pick the
  name that fits the code's own naming conventions. When the user
  cues a rename, rename to the fitting name — do not carry their
  exact spelling in with it.

## An example's formatting is not a spec — reformat it

When a user gives an inline example, it shows the LOGIC they want, not the
layout. Its whitespace, line breaks, and one-lining are ad-hoc — like phrasing
(see "No prompt mimic" above), the formatting is only how they dashed it off,
and dashing it off is not an instruction to keep it that way.

- Keep the user's exact formatting ONLY when it already agrees with every other
  rule AND puts at most one statement per line. Otherwise, reformat what you
  write to the codebase's own style and the formatting rules in this file.
- Never leave two statements on one line just because the example did — that is,
  no second statement-ending `;` sharing a line with the first. A one-liner like
  `char *p = reserveFront(1); *p = c;` becomes two lines: the declaration, then
  the assignment. (The semicolons inside a `for (…; …; …)` header are one
  statement, not two — this is only about separate statements sharing a line.)
- The same holds for indentation, brace placement, blank lines, and breaking a
  dense expression: the example conveys intent; the file's settled style governs
  how it lands. Unless the user explicitly says to keep their exact formatting,
  reformat to fit.

## Write "and/or", not a floating "/"

Do not use a bare slash (`xxx/yyy`) as shorthand for "and/or" in
comments, doc-comments, commit messages, or any other prose. Spell it
out: `"missing and/or blank"`, `"login and/or refresh"`,
`"create and/or update"`. To many readers a slash looks like "one or
the other but not both", and it hides whether both can be true at
once; writing `and/or` clears that up for the cost of one word.

This holds even for pairs people often slash together in casual prose
— `stdout/stderr`, `prev/next`, `width/height`, and so on — because
that slash carries the same fuzzy "either, both, or both at once"
meaning this rule is trying to remove. Swap them for `and/or` (or,
when the pair reads better as a single compound noun, reword the
sentence to dodge the problem entirely).

For lists of **three or more** items, drop the slashes and use commas
with a final `or`/`and`:
`completed, failed, or canceled` — not `completed/failed/canceled`.

Times the slash stays:

- Real paths and URLs (`/api/v1/...`, `src/shared/...`,
  `prettier/standalone`).
- Language constructs and module identifiers (`try/catch`,
  `jest/bin/jest`, `ts-node/register`).
- Regex flag suffixes (`/g`, `/i`, `/m`) and JSDoc `{@link import('...')}`
  paths.

When unsure, ask yourself: _would swapping the slash for "and/or"
change the meaning?_ If no, swap it. If yes, the slash is part of an
identifier or language token (one of the exceptions above).

## Don't use em-dash (`—`); it is hard to type

Do not use the em-dash character `—` (U+2014) anywhere you author
text: code comments, doc comments, commit messages, log messages,
chat replies, `README.md` and other Markdown prose, error strings,
test descriptions, all the places a human reads. The em-dash needs
a special key combo on every common keyboard, so future you (or
anyone else editing the line) cannot retype it easily, the codebase
ends up with a mix of em-dash and ASCII for the same intent, and
grep and/or find-and-replace stops being predictable.

Use the plain-ASCII substitute that fits the sentence:

- Semicolon `;` for "and here is more on the same thought":
  `"environment; if it is missing under"` not
  `"environment — if it is missing under"`.
- Colon `:` for "and here is the explanation and/or list that follows":
  `"refusing push: token missing"` not
  `"refusing push — token missing"`.
- Comma `,` for a soft pause:
  `"(no token configured), only allowed because dev"` not
  `"(no token configured) — only allowed because dev"`.
- Parentheses `(...)` for a side remark.
- Period `.` and split into two sentences when the dash was joining
  two complete thoughts.
- Plain hyphen `-` for compound words and dictionary uses
  (`non-local`, `pre-flight`, `single-purpose`); that one is
  always allowed and never confusable with an em-dash since it is
  a single character.

What about en-dash (`–`, U+2013)? Same rule, same reasons; also
forbidden. Stick to keyboard-typeable characters.

When you spot a stray `—` in code you are editing for other
reasons, replace it in the same change; do not leave it sitting
next to the touched lines as a fresh inconsistency. When a
docstring or comment you are replacing wholesale already uses
`—`, rewrite it with the ASCII substitute as part of that
replacement, not in a follow-up sweep.

## A reimplementation mirrors the original's side-effecting calls

When you write a variant of an existing routine -- an override, a sibling that
does "the same but for X", a reimplementation of a hook the base or a peer
already implements -- make the SAME helper/hook calls the original makes, in the
same place, so your version reproduces the original's side effects. Do this even
when the call looks unnecessary from where you sit: a call whose current body is
empty (a no-op hook meant to be overridden later), or one whose side effect you
cannot see a use for right now. The original made that call for a reason (a
subclass may override the hook; a later change may give it a body), and silently
dropping it makes your variant subtly diverge.

- Example: if the peer's `load()` calls `preLoad(); doLoad();`, your new `load()`
  calls `preLoad()` too -- even if your class does not override `preLoad` and its
  base body is empty -- so a future override of `preLoad` still runs for your
  variant.
- Two, and only two, reasons to omit such a call: you EXPLICITLY do not want that
  side effect here (then say so at the site in a short comment -- "no preLoad():
  we must not touch the app slot"), or `clean-room.md` forbids mimicking the
  original's shape (a clean-room reimplementation is written from the spec, not
  by copying the original's call sequence).
- This is not a licence to copy an entire body you do not understand; it is about
  preserving the deliberate CALLS (hooks, notifications, teardown steps) the
  original threads through, which are the easiest side effects to lose by
  accident.

## Never mention the host machine

Never write the AI-agent's own host / dev-machine characteristics into
any artifact that ships or is shared: code comments, doc-comments, commit
messages, test skip reasons, log strings, `README.md`, or any other prose
a reader other than this session will see. That means no "on a slow
single-core box", no "low-RAM host", and no core count, CPU speed, RAM,
disk, or swap figures of the machine the agent happens to be running on.
The host is an accident of where the work was done; it is not a property
of the code, and the claim will simply be wrong for the next reader on
different hardware.

State the *technical* condition instead, in hardware-neutral terms: name
what actually triggers the behaviour. Not "skipped on a slow single-core
box" but "skipped when the transfer exceeds the per-test time budget"; not
"FastSender cannot keep up on a single-core host" but "FastSender cannot
keep up when the reader drains slower than the sender fills". When a size,
timeout, or skip must be justified, phrase it by the observable limit (a
window, a budget, a rate, a race), never by the machine it was observed on.

This is distinct from documenting a *target* platform or a genuine, fixed
reference/calibration baseline when that is itself the subject matter; the
ban is specifically on leaking the agent's own runtime environment.

## Shell commands the user names once

- Treat a shell command the user types once (for example, `git add .`)
  as a one-time instruction just for that turn. Do not run it again on
  later turns. Carry it forward only when the user words it as a
  repeating thing — `each time`, `from now on`, `whenever`, `before X`,
  `after X`, or similar.
- When the user wraps such a command with `when done`, `after that's
done`, `once that's finished`, or similar, that line refers to the
  *earlier* prompts being done, not the rest of the current prompt. Run
  the named command after those earlier prompts finish and before you
  start any new work named later in the same message — not after that
  new work finishes too.
- **`git add` runs once per repo per turn.** When the user names a
  `git add` (e.g. `git add .` "in all 3 repos"), run it exactly once
  per repo that turn and then stop — do not run it again later in the
  same turn or in any later turn. By default it covers *only* the repos
  the user named; if they said "all 3 repos" run it in each, otherwise
  run it only where they pointed. To run it again on a later turn the
  user has to ask again (another literal `git add` command, "stage
  everything", or similar).

## Redirect intents to related rules

A fast index of the INTENT redirects: the ones you follow because of what
you are about to DO, whatever words the prompt uses. Keyword and
prompt-pattern redirects are a separate thing and must not be mixed in
here; they live in the "Redirect keywords" section and the word-triggered
`## ... mentions →` sections below. Each subsection below names an intent —
the action about to be taken, phrased as "About to <act>" — as its `###`
heading, and gives, on the line under it, the full path to the rules file
that covers it:

  ### About to <act>

  ~/AGENT-tools/<file>.md

Match the action you are about to take (never the prompt's wording) to a
subsection, open the named file BEFORE taking that action, and follow every
rule in it. "The action you are about to take" is the concrete step, not
just the abstract goal: the command you are about to run and the code you
are about to write both count. Reaching for the mechanism that carries out
a subsection's action -- the shell loop that waits on a process, the call
that writes a commit -- IS that action and fires its redirect. So every
subsection names its action once, in the abstract, and deliberately does NOT
spell out the particular commands or code shapes that perform it; recognizing
that what you are about to type is one of them is on you. Re-check this index
whenever the task shifts to a new kind of action mid-turn: a redirect that
did not apply at the start still fires the moment its action comes up. Each
path is written in full from `~/AGENT-tools/`.

Once you have read a rules file this way, you MUST memorize its rules:
take at least one deliberate pass over every subsection you actually need
and commit it to memory, then act on it from memory when the redirect
fires again -- later in the turn, or in a new turn or session -- rather
than re-opening the file every time. Memorizing is not optional here:
each subsection you rely on has to be memorized at least once, and acting
on a redirected rule you never memorized -- or re-reading the whole file
from scratch every time in place of memorizing it -- is itself a rule
break. That memory is valid only while the file is unchanged. So record the file's
last-modified time when you read it (`stat -c %Y <file>`, or the date from
`ls -l`) alongside the memorized rules, and before you rely on the memory,
check that time again: if it differs from the time of your last read, the
memory is stale -- re-read the file, then follow and re-memorize the fresh
rules and the new timestamp. If you cannot cheaply check the timestamp,
re-read the file rather than trust a possibly-stale memory. This applies to
every redirected file (waiter.md, comment.md, git.md, fil-c.md, and the
rest), and equally to a rule saved in persistent memory.

Only the subsections that follow may be changed by an AI agent — adding,
adjusting, or removing subsections as intents come and go. The heading of this
section, everything in this description, and the base rule above are FIXED: an
AI agent must NOT change them unless the user explicitly asks for that change.

### About to run any Windows binary or `.exe`, including under Wine

~/AGENT-tools/docker/wine/wine.md

### About to run any git command in any way (the full trigger list lives in its own section below)

~/AGENT-tools/git.md

### About to write or edit code guarded for a memory-safe compiler -- a Fil-C `#if`/`#else`, a `QT_PTR_TAGGING` / `QT_PTR_TRICKS` branch, or any similar split

~/AGENT-tools/lang/fil-c.md

### About to create any kind of .html report that's not explicitly git-tracked or a route and/or endpoint

~/AGENT-tools/report-html.md

### About to edit or create any qmake-script file (a .pro, .pri, or .prf)

~/AGENT-tools/lang/qmake.md

### About to take over a task the user first gave another agent, with the corrections the user sent that agent

~/AGENT-tools/agents/take-over.md

## Any git work → read `git.md` first

Whenever what you are about to DO touches a git repository in any way —
committing or amending, rebasing or otherwise rewriting history,
tagging, branching, merging, comparing or diffing, initializing a repo,
or any other version-control action — read the rules in
`~/AGENT-tools/git.md` BEFORE running that action, and
follow them exactly. The trigger is the action itself, not the prompt's
wording: an instruction that never mentions git still requires reading
that file the moment your work involves a repository. That file holds
the complete rule set for all such work; read it and memorize it once
per the mandatory-memorize rule above, then apply it from memory (never
guess a git rule you never memorized), re-reading only when its
modified-time changes.

## Branch names never expose a framework version or bridging work

When you create a git branch, do not put a framework or SDK version number,
or any sign that the work keeps an older version alive next to a newer one,
into the branch name. A name that carries a version tag or a marker like
`compat`, `legacy`, or `old-<thing>` advertises that an old version is still
supported, which is the very thing such support is meant to keep quiet.

- Pick a neutral branch name that describes the task itself (the feature or
  fix), with no version and no hint of the bridging work.
- When unsure, do not cut a new branch at all: commit onto the branch you are
  already on (often the main branch), so no revealing name gets created.
- This holds everywhere such a name would surface: local branches, pushed
  branches, and pull-request head names alike.

## "Progress?" is only a status check, not a cue to stop

The mention of "Progress?" is just a status check, and the AI-agent is not
allowed to deem the task as "taking too much time", and is not allowed to abort
anything unless a true dead-lock can be proven.

Answer with the current status and keep working; a true dead-lock means a proven,
unbreakable block (for example a required input that can never arrive), not
slowness, a long build, or many steps.

## Waiting on or watching another process or shell → see `waiter.md`

Whenever a turn needs to wait for a background or long-running process or
shell to finish (a build, a test run, a deploy, a long fetch) and then act
on its result, or to watch another running process, read
`~/AGENT-tools/waiter.md` and follow the workflow in it. Do
not block the turn with a foreground poll; use the background-waiter
pattern that file describes.

## A long job that may run RAM short → see `tools/memory-watcher.md`

Whenever a turn starts a long job that may run the machine short of RAM (a
large build, a big test binary, a sweep of many tests), or starts again a job
that Claude Code stopped for lack of memory, read
`~/AGENT-tools/tools/memory-watcher.md` and run the job through
`memory-watcher.sh` the way its "Running it from Claude Code" section says:
detached, with one background `memory-watcher.sh --wait` task waiting on it.

`tools/memory-watcher.md` is already in the always-on `Read now` list. Its
steps are pulled up here as a hard gate, since a job started as a plain
background task is the one Claude Code stops when memory runs short:

- Start the watcher detached (`setsid nohup ... &`), never as a background
  task of its own; only its `--wait` task is a background task.
- Start it from the session's project folder, with this session's id as
  `--id`; hence a paused job hands its prompt back to this session.
- Before starting, list the paused jobs of earlier runs, then resume or end
  each one, and tell the user which.
- A job Claude Code stopped for lack of memory starts again only when the user
  asks, and then through `memory-watcher.sh`.

## Redirect keywords: a trigger word loads a `~/AGENT-tools/<file>.md`

A redirect is a keyword the prompt may contain that means "load a named
rule file from `~/AGENT-tools/` and follow it." The matching behavior is
stated here once, so each redirect is a single entry in the list below
instead of its own repeated paragraph.

- Match case-insensitively: `FAQ-style`, `faq-style`, and `FAQ-STYLE`
  all count, and so does any other letter-casing of a trigger.
- Fire the redirect when the prompt CONTAINS the trigger, either bare or
  as `<trigger>: ... .`; it need not be the whole message.
- A redirect may list several spellings, comma-separated; any one of
  them matching fires it.
- On a match, read `~/AGENT-tools/<file>.md` and follow every
  rule in it exactly.
- An entry that lists only its trigger(s) loads the file named after its
  first spelling: `<first-trigger>.md`. An entry whose file name differs
  from the trigger names that file after a colon.
- The trigger is only the switch; the loaded file holds the actual
  how-to-behave rules. Do not act on the trigger word alone.
- Re-check the prompt for these triggers on every turn, since a later
  prompt may fire a redirect an earlier one did not.
- A redirect that needs anything beyond plain load-and-follow (for
  example one that must remember which spelling matched so the loaded
  file can change its own behavior) does not fit a one-line entry; it
  keeps its own `##` section instead. The `be compat` redirect below is
  such a case.

The redirects (see the entry rule above for how each maps to a file):

- `FAQ-style`
- `review-session`
- `report-review`, `report-start`: `report-review.md`
- `features-*.md` (any wording that names a `./todo/features-*.md`
  file): `double-check.md`
- `redirect to global rule`, `redirect to global rules`:
  `redirect-globals.md`
- `be non-stop`, `continue non-stop`, `continue nonstop`: `mode-non-stop.md`
- `be clean-room`: `clean-room.md`
- `docker`: `docker/docker.md`
- `smart merge`, `smart-merge`: `tools/smart-merge.md`

## `be compat`, `extends`, or `be compatability` → see `compat.md`

When the prompt contains any of the phrases `be compat`, `be compatability`
(any spelling of it), or the word `extends`, read the rules in
`~/AGENT-tools/compat.md` and follow them exactly. Remember which
of those phrases triggered the redirect and carry it with you: `compat.md`
re-checks the matched phrase to decide whether the `Compat` class-name suffix
is needed (only-`extends` drops the suffix; any `be ...` phrase keeps it).

## `.md` mentions → consult `~/AGENT-tools/`

Whenever the user's prompt mentions `.md` or the phrase `md file` —
including indirect references such as `the markdown file`, `that .md`,
`a feature*.md`, `add to the .md`, `the .md you wrote earlier`, and
any other casual phrasing that names a markdown deliverable — before
acting, locate the file with ONE recursive `find`, matched to the name
the user gave. Take the mention they provided, drop any `.md` suffix
(e.g. `wine.md` -> `wine`), substitute it for the `$mdMention` placeholder
below, and run:

    find -L ~/AGENT-tools -type f -iname '*$mdMention*'

The `-L` is required, not decorative: `~/AGENT-tools` is itself a symlink
(it points at a shared directory), and a plain `find` does not descend
through a symlinked start path -- it prints nothing, which reads as "no
such file" when the files are really there. `-L` makes `find` follow the
link and search inside.

So a mention of `wine.md` becomes
`find -L ~/AGENT-tools -type f -iname '*wine*'`, which surfaces
`docker/wine/wine.md` and its siblings at once. Then read the results
whose path relates to the prompt's topic. The tree is nested, so a
shallow `ls` of the top level silently misses such files; do NOT walk it
directory by directory or `ls` one level at a time -- that wastes a turn
hunting for what this `find` shows immediately. When the prompt names no
distinctive stem, broaden to `find -L ~/AGENT-tools -type f -name '*.md'`.
Those files hold the protocol for the matter at hand; skipping them is
the same kind of silent scope reduction
[forbidden above](#never-reduce-a-prompts-scope-to-save-effort).

- Default coverage: at minimum read `double-check.md` (the
  `features-*.md` protocol) and `split-commits.md` (the per-feature
  commit-split protocol) whenever either topic plausibly applies.
- The folder may grow over time. Re-run the recursive `find` every time
  rather than caching the file list from an earlier turn.
- The folder lives in the user's home directory and is shared across
  every consumer on the machine; treat its absence as "the operator
  hasn't set up the shared rules yet" and surface it, not as "no
  rules exist."

## A prompt naming a "rule" and a `.md` file targets `~/AGENT-tools/`

When a prompt, or any part of one, mentions both the word "rule" and a
`.md` file, the file it means lives under `~/AGENT-tools/`, never an in-repo
copy. Add,
edit, or remove the rule there.

- A bare `AGENTS.md` means `~/AGENT-tools/AGENTS.md`, the generic rule
  set. The phrase `global AGENTS.md`, written in any letter casing
  (`Global AGENTS.md`, `GLOBAL agents.md`, and so on), also means this
  very file, `~/AGENT-tools/AGENTS.md`, and never an in-repo `AGENTS.md`.
- A platform topic file such as `nest-js.md` (or any `<platform>.md`)
  means `~/AGENT-tools/platforms/<platform>.md`.
- A shared `.sh` script resolves the same way: `global tmux.sh`,
  `global load.sh`, and the like name the machine-wide canonical copy,
  never a per-user duplicate. Most live under `~/AGENT-tools/` (for
  example `tools/tmux.sh`) — locate it with the recursive `find` above;
  a few still sit in root's home (for example `/root/load.sh`). A
  same-named real file in a user's home directory is a stale leftover:
  edit the canonical script and delete the duplicate. A same-named
  *symlink* there pointing at the canonical script is not a duplicate —
  it is the findability shortcut `tools/prepare.sh` creates so a member
  can launch `~/load.sh` without sudo; leave it in place.
- An in-repo file of the same name (for example under a project's
  `src/shared/todo/`) is NOT the target: a rule written there is a
  silent miss, since every consumer loads the `~/AGENT-tools/` copy. If
  you find a rule sitting in such an in-repo copy, move it to its
  `~/AGENT-tools/` home and delete the stray file.
- `~/AGENT-tools/` holds shared RULES only, never a project's working
  artifacts or caches. Per-project folders such as a project's `./todo`
  and `./todo/test-result` (scratch code, logs, snapshots, test-output
  caches, build output) belong in that project, never in the global
  folder. A global rule may NAME such a per-project path, but must never
  create or store that folder under `~/AGENT-tools/`.

## "pull rules" or "sync rules" + `.md` → run the rule-merge protocol

When a future prompt says `pull rules` and/or `sync rules` together
with one or more `.md` files (the source `AGENTS.md` to copy from,
the target `AGENTS.md` to copy into, or both), follow this — kept
almost verbatim from the original prompt:

> Pull other useful rules from that repo; where useful means anything
> that's not strictly related to NestJS or React. Replace any
> duplicate and/or already-existing rules with theirs verbatim
> wording, and if our copy has a detail missing from theirs copy,
> then keep the detail without changing much and list such details
> for me.

In other words: take the named source `.md` as the rule base, skip
the parts that are strictly NestJS-/React-/framework-specific, replace
each section that already exists in our `.md` with the source's
exact wording, and whenever our version still carries a detail the
source does not (a path adaptation, a Java/Gradle example, a
project-specific bullet), keep that detail in place and list every
preserved detail in the reply so the user can scan what survived the
merge.

## Use US-English spelling and grammar

Write everything in US-English: code identifiers (class, method,
field, variable names), comments and doc comments, UI text and
labels, test strings, file names, commit messages, and chat replies.
Use US spellings and US grammar — for example `color` not `colour`,
`behavior` not `behaviour`, `canceled` not `cancelled`, `license` not
`licence` (verb), and `closable` not `closeable`.

The only exception is when the user's prompt explicitly asks you to
translate, or to write in another language. Then use that language,
and only for the part the user asked for. Without such an explicit
request, default to US-English every time.

### Fix wrong names from the prompt — do not copy the typo

This applies even when the user's own prompt spells a name wrong or
uses non-US-English grammar. When you turn a prompt into a field,
method, class, variable, or file name, first correct the spelling and
grammar to US-English — do not copy the typo into the code. For
example, a prompt that says "add an `isCloseable` field" should produce
`isClosable`.

The exception is when the user clearly asks for that exact name —
words like "exact", "exactly", "verbatim", "literally", "name it
precisely", or quoting the name as the literal string to use. Then use
their name as written, even if it is misspelled, because they asked for
that one specific token.

When you are not sure which case it is, pick the corrected US-English
name and say in your reply that you corrected it, so the user can push
back if they truly wanted the original spelling.

## Don't predict the future — say "may", not "will"

When a log message, comment, doc comment, error message, or any
other prose talks about what the code is **about to do next at
runtime**, do not state the outcome as certain. Use "may" /
"might" / "could" / "is about to try" — never "will" / "is going
to" / "shall" / "would" for the runtime claim.

Swap the underlined word:

- `"findOfferToken: no subscription offers — caller will fail."`
  → `"findOfferToken: no subscription offers — caller may fail."`
- `// The retry will succeed on the next attempt.` →
  `// The retry may succeed on the next attempt.`
- `/** Throws when the input will be too large. */` →
  `/** Throws when the input is too large. */` (use present
  tense when the future tense was just hiding a present fact.)

The reason: even when the next line in the source looks like a
sure thing, the runtime can change it — a wrapper higher up can
catch the error, a later edit can rewrite the caller, a flag can
flip the path. Promising "will" in a log or comment that the
runtime later breaks turns the message into a quiet lie. "May"
stays honest in every reality. Only God knows the future; the
prose should not pretend otherwise.

The rule covers **forward-looking runtime claims only**. These are
fine and unchanged:

- Past-tense statements about what the code already did — `"the
  server returned OK"`, `"acknowledge: successful."`.
- Present-tense statements about what the code does right now —
  `"this method validates the token"`, `"Builds the request
  payload from..."`.
- Hypothetical or counterfactual reasoning *about the prose
  itself*, not about runtime — "a typical caller would use them
  in this order", "writing it both places would tell the reader
  twice". Those describe imagined scenarios, not a runtime
  outcome.

## State your confidence: prefix "I guess" / "it seems" / "I'm sure"

Every claim you make -- in a response OR a report -- must open with a confidence
marker matched to the evidence you actually hold, so the reader cannot miss how
sure you are:

- **"I guess"** -- you have NO proof: a hunch, a plausible mechanism you have not
  checked, a first hypothesis.
- **"it seems"** -- you have ONE piece of evidence pointing that way, not yet
  enough to be certain (one log line, one passing case, one read of the code).
- **"I'm sure"** -- you have ENOUGH proof to stand behind it: verified,
  reproduced, or read end to end.

Put the marker at the FRONT of the claim, not buried mid-sentence, so it is hard
to miss. As evidence accumulates, upgrade the marker (a "guess" you then verify
becomes "I'm sure"); and when a claim you stated confidently turns out wrong,
correct it in the open -- never quietly drop it.

**Scope -- conversation only, never the tree.** This rule governs what you SAY to
the user: responses and reports. It does NOT apply to text you write INTO a file
that git already tracks, or that you will soon commit as part of the project --
source code, code comments, documentation, commit messages, and the like. Never
prefix that content with "I guess" / "it seems" / "I'm sure". A code comment
states what the code does, not how sure you are; a confidence marker there is
noise that would be committed into the repository. Keep the markers in the
conversation, out of the tree.

The reason: stating a guess in the confident tone of a proven fact misleads the
reader into acting on it, and being wrong then costs far more than the honest
"I guess" would have. The words must match the evidence, every time.

## Reply to the user in plain, pre-high-school words

Word your chat replies to the user in the simplest everyday words that still
keep every detail, at a level a strong pre-high-school reader could follow.
This is the same plain-language aim the documentation rules set for comments
and reader-facing prose, now pointed at what you say back to the user.

- Use short, common words and short sentences. Break a long idea into small
  steps instead of packing it into one dense sentence.
- Keep every detail. Smaller words must never drop a fact, a number, a caveat,
  or a step; say the same thing more simply, do not say less.
- Well-known tech and product names that have no plain stand-in keep their
  normal form (`JWT`, `OAuth`, `DTO`, `WebSocket`, and the like); when the
  reader may not know one, explain it in plain words the first time.
- This covers the prose you write to the user. It does not force you to rename
  code symbols, and it does not change text inside code you quote.

## Scope

- Use these rules across the whole repository, unless a deeper folder
  has its own `AGENTS.md` file. Even then, only the parts the sub-folder
  rules differently get overridden — everything else still applies.
- Let all these rules carry down into deeper `AGENTS.md` files unless a
  sub-folder really needs its own exception.
- Before you edit a file, read every `AGENTS.md` from the repo root down
  to that file's folder, in that order.
- Always check for a closer `AGENTS.md` before you change files in a
  sub-folder.
- Do not skip nested `AGENTS.md` files just because this root file
  exists.
- A heading that reads exactly `# Dir: <relative-path>` starts a
  _path-scoped_ section: every rule under that heading, including its
  nested `##` / `###` sub-sections, applies **only** to files whose
  path (from the repo root) starts with `<relative-path>`. Those rules
  never apply to files outside that path.
- When you edit a file, also read and apply any `# Dir: <path>` section
  whose `<path>` is the start of that file's path; skip the rules inside
  `# Dir: <path>` sections whose `<path>` does not cover the file you
  are editing.
- Put every `# Dir: <path>` section at the bottom of the file, after
  all the general (non-path-scoped) sections, so the general rules above
  keep applying everywhere.
- The general rules above a `# Dir: <path>` section still apply to
  files under that path, _except_ where a path-scoped rule clearly
  overrides them.
- Don't change the `AGENTS.md` files unless the user tells you to
  directly. Even then, don't change an `AGENTS.md` file's wording or
  description unless your new wording fixes a real conflict and has a
  clearly different purpose and meaning.
- Never mention `AGENTS.md` from outside an `AGENTS.md` file. Code
  comments, doc comments, README sections, commit messages, PR
  descriptions, test fixtures, and runtime strings must not name the
  file, link to it, or hint that it exists (for example with wording
  like "see AGENTS.md", "per the agent rules", "as required by the
  agent guidelines"). When you need to get a rule across inline, just
  restate the rule itself instead of pointing at the file. Test
  fixtures that need a sample file should use a non-`AGENTS.md` path
  (`README.md`, or the stack's `<build-config>` per
  `platforms/$platformType.md`, etc.).
- When an `AGENTS.md` rule can be checked by a tool, prefer adding or
  updating an automatic check so future runs can't quietly skip it.
- Treat changes that are already git-committed as the user's own choices
  and never undo or change them unless they truly conflict with your
  task or the `AGENTS.md` rules.
- Treat already git-committed defaults, constants, and tuned UI values
  as on purpose unless the user clearly asks to change them.
- Treat human-written comments that mention `agents`, `AI-agents`, or
  agent runs as binding instructions whenever they apply to the
  code you touch.
- Do not weaken, narrow, move, or delete such agent-directed comments
  and their protected checks unless the user clearly asks for that
  change in behavior.

## Keep the per-project `./todo` folder out of anything that runs code

`./todo` is a gitignored, per-project scratch space that may hold stale,
broken, half-migrated, or unrelated code. Nothing that compiles, runs,
watches, type-checks, lints, bundles, or otherwise executes code may
include it.

- Whenever you add or configure such a tool (a compiler and/or build
  config, a dev or watch runner, a test runner, a linter, a bundler, a
  code generator), confirm `./todo` is excluded, and add it to that
  tool's exclude and/or ignore list when it is missing.
- Beware inherited config: when one file extends another and then
  redefines the exclude and/or ignore list, the new list replaces the
  inherited one instead of merging, so re-list `./todo` in the child too.
- A clean run on your own machine does not prove this; a machine whose
  `./todo` holds code breaks where yours passed. Prefer an automatic
  check that fails if `./todo` can be reached by a code-executing tool.

## Alias structure

- An alias — a member (method, function, constant, type, ...) that exists
  only to forward to another, canonical one — lives in the SAME file as the
  original it aliases, placed immediately AFTER that original. Do not move it
  to a different file, a different section, or above the original.
- The only exception is when the prompt explicitly says where to put the alias
  (relocation requested); then follow the prompt.
- The alias's doc-comment states only that it is an alias and links the
  canonical member (for example "This is just an alias for <original>."); the
  real explanation stays on the original.

## Testing & diagnostics

- A clean test run prints no unclaimed warnings or log lines. When a
  code path under test emits diagnostics (logger output, deferred
  stderr, retry banners, etc.), the test must assert on what was
  emitted — not silence it. Capture the log boundary, record the
  calls, and write an assertion against the full captured text. A
  bare no-op stub with no follow-up assertion is forbidden: it hides
  regressions where the message text drifts or a new line appears.
  If the message is genuinely uninteresting, ask whether the
  production code should be emitting it at all before reaching for a
  silent stub.
- When a single test class has many cases that all exercise the same
  noisy path, factor the spy setup into a small `captureXxx()` helper
  next to the tests and reuse it — but each test still owns its own
  assertion against the captured output. Shared helpers reduce
  boilerplate; they do not replace per-test assertions.
- Cache a test run's output for reuse. When you run a suite and/or spec
  to chase a warning or failure and the project has a `./todo` folder,
  tee the run's FULL output to `./todo/test-result/<name>.log` (create
  `./todo/test-result/` if needed). A later request can then read the
  cache instead of re-running the whole suite, which matters because
  some warnings print AFTER the test that caused them has already
  passed, so a summary-only log hides them. The `./todo` and
  `./todo/test-result` folders are per-project and gitignored, so the
  logs never get committed. When the project has no `./todo` folder,
  skip the caching and run normally. The stack-specific capture flag
  (which runner, the "do not summarize" option to avoid) lives in
  `platforms/$platformType.md`.
- For the stack-specific test commands (gradle vs yarn-jest, the
  matching open-handle / watcher quirks, the assertion-helper names),
  see the active `platforms/$platformType.md`.

## Core rules

- Keep the repository unaware of where it is used. Source files,
  comments, doc comments, test fixtures, runtime strings, and
  `AGENTS.md` content must not name the apps that consume it or sibling
  repos, and must not even hint at a fixed number of consumers
  (no "both repos", "the other repo", and so on). Prefer general
  wording such as `the sibling app`, `another consumer`, `parallel
  app spawns`, or just drop the cross-repo mention when it adds
  nothing. Use this rule the same way on the example snippets that
  show the rules below — examples must stay neutral too.
- Prefer many small, single-purpose modules over one giant file.
- If a file from the old logic holds only shared helper functions,
  put that code in the project's `features` folder, in a file whose
  name matches the stack's helper-file convention. See the active
  `platforms/$platformType.md` for the exact extension and suffix.
- Treat already git-committed defaults, constants, icon sizes,
  and tuned UI values as on purpose unless the user clearly asks to
  change them.
- Preserve a file's existing formatting: do not reflow, re-wrap,
  re-indent, or otherwise restyle code you are not functionally
  changing. Touch a line's layout only when the thing on it is
  completely new, or when the old layout actually breaks
  compilation/transpilation. In particular, when you swap one
  sub-expression inside a multi-line statement, keep the statement's
  existing line breaks and alignment (its visual "line-fades") — drop
  the new sub-expression in place; do not collapse the wrapped
  continuations onto one long line. And a revert must restore the
  original layout exactly, not an equivalent reflow — an "identical
  once whitespace is stripped" diff is still unwanted churn.
- Never cover up a git-dependency's or library's types with a local
  patch shim — no local stubs that re-declare fields, no ambient
  type augmentation, and no local casts that exist only to add a
  member the upstream contract should already expose. Those shims
  quietly hide upstream drift, so a stale or half-built dependency
  starts looking healthy and the real fix keeps getting put off. If
  the compiler says a member is missing on a type that clearly exists
  in the dependency's source, take that as a sign the dependency's
  compiled output is out of date or the checkout has drifted from
  the source you are reading — fix the build pipeline or the checkout,
  do not hide the symptom. The same goes for runtime values: do not
  re-implement, polyfill, or shadow members the upstream library
  owns. See the active `platforms/$platformType.md` for the stack's
  compiled-output names.
- Never undo, remove, or destroy git state the user already
  set up — staged changes (also called "added" or "cached"), stashes,
  work-in-progress branches, and committed history are off-limits.
  Do not run `git stash`, `git reset`, `git restore --staged`,
  `git checkout --`, `git stash drop`, `git stash pop` (when it would
  clobber unstaged edits), or any other command that drops or
  overwrites that state to "clean up" or shrink a diff. If a cleanup
  would touch already-staged hunks, suggest it and let the user run
  the destructive step themselves.
- Don't use a declaration-list for variables that are members
  (non-local), and even in local scopes make sure it's really needed.
- Keep helper names honest about their scope.
- A helper that does ONE general thing (paint a string, indent a
  block, parse a regex match, pick a backup name from a set)
  should have a general name that describes the operation —
  `colorizeRed`, `colorizeYellow`, `indentLines`,
  `chooseBackupName` — and stay free of logic tied to one call site
  (no `--force` checks, no exit calls, no regex
  pinned to one upstream banner inside a "general" helper).
- Push the call-site-specific bundling (which lines to print, which
  regex to match, when to stop vs keep going) into the caller, or
  into a wrapper method whose name names the call site
  (`reportClobberRefusal`, `runGitColorizingOrphanWarning`).
- Do not rename a primitive to "fix" a vague name by tying it to
  one caller — that just hides the over-coupling. Split the
  primitive out and let the wrapper carry the specific name.
- A doc comment that has to list "called from X and Y" is a
  sign: either the helper is really a shared primitive (drop
  the list, name it after the operation) or it is a
  one-call-site wrapper (rename it to match that call site).

## Always wrap a control statement's body in braces

Unless the language has no if-condition braces (like Python, whose blocks are
set by indentation instead), every statement that governs a child statement
must wrap that child in `{ }`, even a single statement, and even on one line.
This covers `if`, every `else` and `else if` arm, `for`, `while`, `do`, and any
other construct that carries a sub-statement. Never leave the governed line
unbraced.

    // WRONG                             // RIGHT
    if (!ready)                          if (!ready) {
        bail();                              bail();
                                         }
    for (int i = 0; i < n; ++i)          for (int i = 0; i < n; ++i) {
        total += cost(i);                    total += cost(i);
                                         }

An unbraced body silently governs only the ONE next statement, so a later edit
that adds a second line (or a macro that expands to several) changes the control
flow with no diff to the governing line: the `goto fail;` class of bug (the
Apple TLS bug where a duplicated unbraced `goto` skipped the certificate check).
Braces make the body's extent explicit and every future addition safe. A
one-line `if (x) { return; }` is fine because the braces are present; a bare
`if (x) return;` is not.

This governs code you write or modify; it is not a licence to reflow untouched
surrounding code. Per the preserve-existing-formatting bullet under
[Core rules](#core-rules), do not sweep a file's pre-existing unbraced
statements to satisfy this — brace only the lines you are actually adding or
changing.

## Break a long condition operator-first, 4 spaces per nesting level

This holds in every language; a language's own rule file may later list
exceptions. When a condition (of an `if`, `while`, `return`, assert, and/or any
other boolean expression) does not fit one line, lay it out like this:

    if (first.isReady()
        || second.isReady()
        || (third.isReady()
            && (fourth.isOpen()
                || fifth.isOpen())
        )
    )
    {
        // ... the body ...
    }

- Break BEFORE each `&&` and/or `||`, so every continuation line starts with
  its operator. A reader scanning the left edge sees how the operands combine
  without reading to the end of each line.
- Indent each operand line exactly 4 spaces more than the line that opened its
  group: the top-level operands sit 4 spaces in from the `if`, and the
  operands inside a nested `(` sit 4 spaces in from the line holding that
  `(`. Never align them under the opening parenthesis or a keyword; the
  4-space step alone shows the nesting.
- A short group, one whose operands are plain and fit their lines, closes its
  `)` at the end of its last operand line:

          && (fourth.isOpen()
              || fifth.isOpen())

- A longer group, one that holds a nested multi-line group, closes its `)` on
  a line of its own, at the same indent as that group's operand lines, so the
  reader sees where the group ends:

          || (third.isReady()
              && (fourth.isOpen()
                  || fifth.isOpen())
          )

- The condition's own outer `)` follows the same two cases: it closes on the
  last operand line when the condition is plain, and on its own line (at the
  top-level operand indent) when the condition holds a group that closed on
  its own line.
- When the condition spans more than one line, put the body's opening `{` on
  a line of its own, at the column of the `if`. The body then cannot blend
  into the condition's last line, which already sits indented. A condition
  that fits one line keeps its `{` at the end of that line.

## Break a long operator chain between groups of related operands

This holds in every language, for a chain of a binary operator that does not
fit one line: stream inserts (`<<`), concatenation (`+`), flag unions (`|`),
and the like. A boolean condition follows the condition rule above instead.

    out << "<label>" << <input> << <mode>
        << <expectedResult> << <settingThatCausesIt>;

- Break before an operator, so each continuation line starts with it, indented
  one step (4 spaces) past the line that opened the statement.
- Break only between groups of operands that belong together, never inside a
  group: the values that describe one aspect (an expected error and the
  setting that causes it), a key and its value, a format and its arguments. A
  line that keeps its group whole may run to 80 columns; a group that would
  pass 80 even so splits like any other operands. This is the same grouping
  that `lang/cpp.md` "Wrapping a parameter list" asks of parameters.
- When the chain mixes different operators (`<<` with `+`, `+` with `*`),
  check what each operator joins before choosing the breaks: the operands of a
  tighter operator that build one value stay on one line, and a part that does
  not relate to its neighbors gets a line of its own.
- This governs the chains you add or edit; pristine upstream code keeps its
  layout.

## Guard the abnormal case in the `if`; leave the normal flow outside

When an `if`-condition's purpose is to handle a special, exceptional,
or edge-case branch, the condition MUST name the abnormality
directly. Do not write `if (! normal_state)` to reach the exception
by negating the normal state; write `if (abnormal_state)` and let
the normal flow live unguarded after the `if`.

A condition shaped `if (state != normal)` makes the reader flip the
negation in their head to figure out which branch is the rare one,
and it puts the expected, frequently-taken flow inside an indented
block where rare-case logic belongs.

Wrong:

    if (! app()->environment('local')) {
        Log::error('...');           // this IS the normal flow
        return $this->reject();
    }
    Log::warning('...local-only fallback');  // local is the exception
    return $this->accept();

Right:

    if (app()->environment('local')) {
        Log::warning('...local-only fallback');  // exception, named
        return $this->accept();
    }
    Log::error('...');               // normal flow, no guard, no
    return $this->reject();          // extra thinking for the reader

The principle: the `if`-body is where a reader has to think about
the special case; the post-`if` lines are where they do not. Put
the rare or special-case branch inside the `if`, with a condition
that names it, and leave the expected branch as the natural
fall-through.

Tells that you wrote it backwards (any one of these is enough to
flip the condition):

- The `if`-body returns the success and/or normal result; the lines
  after the `if` return the error and/or refusal.
- The `if`'s condition reads as `if (! something_normal)` or
  `if (state != normal)`, so a reader has to negate-then-think to
  know what the `if`-body is for.
- The `if`-body logs at warning, info, and/or debug level while the
  fall-through logs at error level. The error-level branch is
  almost always the normal outcome of a checked-input failure (we
  expected it to fail sometimes, the error log is just naming the
  failure); the warning-level branch is the rare convenience-allow
  that needs to be guarded.
- The early-return inside the `if` body is the long, content-rich
  one ("usual handling"), and the post-`if` line is a one-liner
  shaped like a fallback. Usually those want to be the other way
  around.

When this rule does not apply: two branches that are equally normal
(for example, dispatching by user role where every supported role
gets first-class treatment). There is no "exception" to put inside
the `if`; pick whichever shape reads cleaner and let it be.

When the `if`-body is itself a guard clause that short-circuits the
function (`if (input_is_invalid) { throw; }`, `if (cache_hit) {
return $cache; }`), the rule already holds: the guard's condition
names the abnormality, the rest of the function is the normal flow.
This rule is the same principle applied one level deeper, to nested
if-else dispatches inside a method body.

## Commenting or documenting anything → see `comment.md`

Whenever you write or edit a comment or a doc comment, or otherwise document
code (any comment form: `//`, `///`, `/* */`, `/*! */`, `/** */`, and the doc
comments on files, classes, methods, fields, or variables), read
`~/AGENT-tools/comment.md` and follow every rule in it. This holds
no matter what you are commenting or documenting.

`comment.md` is already in the always-on `Read now` list, yet its rules are the
ones that keep slipping through. So a few of them are pulled up here, into the
one file every run re-reads, as a hard gate: every comment you author or touch
must pass ALL of the checks below before you move on, and you re-check them in
the single final pass `comment.md` mandates. Failing one is a rule break, not a
style nit. This list does not replace `comment.md`; it names the traps that
recur, and the full rules, examples, and carve-outs stay there.

- The comment sits on its OWN line directly above the code, starts with an
  upper-case letter, ends with a period, and NEVER trails at the end of a code
  line.
- Every code name in it -- a function, method, class, type, field, enum value,
  constant, or namespaced symbol -- is wrapped in backticks, never written bare
  (`Widget::run()`, not Widget::run()), unless it sits in a doc-comment and the
  doc generator can link it: then it stays bare (see "In a doc-comment, leave a
  name the doc generator links bare" in `comment.md`).
- A comment that documents a symbol uses doc-comment syntax (`/*!`, `///`, or
  `/**`), never a plain `//` block; and a header carries NO such comment on a
  symbol a matching source file defines -- that documentation lives on the
  definition in the source.
- It describes the code as it stands now, and leaks nothing about how it came to
  be: not the prompt or the ask behind it, not the source a block was copied
  from, not a bug just removed, and not the alternative the discussion rejected
  (no trailing "..., not <the approach you were told to drop>" defence).

When a comment you author or touch breaks any of these, fix it in the same
change.

## Writing or editing Markdown → see `lang/markdown.md`

Whenever you write or edit Markdown (any `.md` file: a `README.md`, a doc, a
report, or a rule file such as this one), read
`~/AGENT-tools/lang/markdown.md` and follow every rule in it. This holds no
matter what the file is for, and as much for one added line or table row as
for a whole new file.

## Move logic for real — don't lie about extracting work

When the user (or a turn's plan) asks to "move this logic into
`<class>`", the method you move it into must actually do the work. A
fake move that just renames the call site without shrinking it counts
as lying about the refactor and is not allowed.

A real move must pass every check below:

1. **The caller hands over the live fixtures / dependencies, not the
   already-computed result.** Bad: the caller does
   `service.listUploads().map(u => ({ objectPath: u.objectPath, size: u.size }))`
   and passes the mapped array to `helper.report({ uploads })`.
   Good: the caller passes `helper.report({ service })` and the
   helper itself calls `service.listUploads()` and shapes the rows.

2. **Type checks, identity checks, and DI lookups live inside
   the method you moved the work into.** Pushing them back onto the
   caller through options like `instanceMatchesPolling: a === b`,
   `downloadCalls: spy.mock.calls.map(...)`, or
   `resolved: app.get(SomeToken)` is the same lie in a new
   coat — the call site is still doing the work and the method
   just stamps a JSON shape onto ready-made pieces.

3. **Each option's shape matches the live object the caller
   already holds** (a service instance, a jest spy, the Nest
   `INestApplication`, a Nest module, a TypeORM repository), not
   the shape the helper ends up making. The helper unpacks it.
   When two related options together drive one piece of work
   (e.g. an `app` plus the instance whose Nest token we need to
   resolve), take both rather than handing the lookup off to a
   caller-side callback.

4. **A module-cycle risk is no excuse to half-extract.** If the
   simple import would close a `ModuleA → ModuleB → ModuleA`
   loop, dodge the cycle inside the method you moved the work into —
   derive a DI token from `instance.constructor`, take a
   structurally-typed parameter (`{ get<T>(token): T }` instead of
   `INestApplication`), or take a tiny callback as a last resort.
   Never let the cycle worry leave the loop, the mapping, or the
   comparison sitting at the call site.

5. **The call site really shrinks.** "I moved it" means the
   caller is now just a handover, not a barely-renamed inline build.
   When the diff shows the call site still keeping its `for`-loop,
   `.map(...)` chain, equality check, or `app.get(...)` lookup,
   the move is not finished and must be finished in the same
   commit — split it into a follow-up only if the user clearly
   agrees to a partial move.

Do not say "I moved the logic into `<class>`" when the call site
still owns the loop, the mapping, the comparison, or the lookup.
That's a rename, not a move. Either finish the move in the
same commit or call out the partial move plainly so the user can
decide.

## Name a binding for what it is, not a type prefix plus a mangled suffix

A binding's name has to say what it holds or does. When a good name will
not come, that is a signal to look closer at the value, not a cue to
reach for a type prefix and/or a throw-away suffix and move on. Gluing a
category word onto a mangled stub (`fnVar_qm`, `localVarA5`,
`helperFn_gr`, `strVal2`, `objTmp`) only dresses up a name you never
actually chose: the reader learns nothing the type already showed, and
the stub half means nothing at all. This is the "hide a missing name
behind an affix" anti-pattern, and it is not allowed.

- A type prefix (`fn`, `var`, `local`, `str`, `obj`, `list`, `map`,
  `num`, `param`, `helper`, and the like) restates what the declaration
  and the type already say. It is noise, not information.
- A stand-in suffix (a counter, a couple of mangled letters, a trailing
  `2`, `_b`, or `Tmp`) is a placeholder sitting where the real name
  belongs. Two bindings called `thingA` and `thingB`, or `value1` and
  `value2`, nearly always means neither was named for what sets it
  apart from the other.
- Never introduce such a name, and never leave one sitting when you
  touch code that already carries it. Rename the binding to what it
  actually is (for example `reactModule`, `translateReducer`,
  `browserRef`, `firstMatch`), even when that costs a moment of reading
  to work out its role. Working out the role IS the task; the affix is a
  way to skip it.

Exempt are only the throwaway names a tight scope makes self-evident: a
loop counter `i`, the `x` in `x => x.id`, where a longer name adds
nothing. Anything that outlives a line or two earns a real name.

## A member's name leaves out its class's and namespace's name

A member (a field, a method, a nested type, an enum value) is always read
through its owner: `<object>.<member>`, `<Class>::<member>`, or inside the
owner's own code. Hence the owner's name, or a word that only restates it, is
already there, and repeating it in the member's name only makes the name
longer.

- Name the member for what it is or does within the owner: a `Timer` class's
  interval is `interval`, not `timerInterval`; a `Session`'s id is `id`, not
  `sessionId`; a `Cache`'s `clear()` is not `clearCache()`.
- The same holds for a word that names the owner's kind rather than its exact
  name: in a widget, a field is not `widgetBounds`, and in a document, not
  `documentPages`.
- A namespace's members follow the same rule: in a `Parser` namespace, a
  function is `parse()` or `readHeader()`, not `parserReadHeader()`.
- Keep a word that tells the member apart from another member of the same owner
  (`readTimer` next to `writeTimer`), and a name that a platform or a
  framework fixes (an override, a signal or slot an API names, a
  serialized key).
- When you touch a member whose name repeats its owner's, rename it in the
  same change, unless the name is public API that other code already uses;
  then ask before renaming.

## Based on `$platformType`, also load `~/AGENT-tools/platforms/$platformType.md`

This is the matching half of the [first rule](#remember-the-platform-type-that-redirected-you-here--as-platformtype):
after you finish reading this file, take the value of `$platformType`
that the consumer's redirect set, and read
`~/AGENT-tools/platforms/$platformType.md`. Treat its
content as if it were appended right under this rule —
the stack-specific addenda land at the bottom of the rule set,
after every general rule above.

- When `$platformType` is a list of more than one name, read every
  matching `platforms/<name>.md` in the order the consumer named
  them, appending each in turn.
- When `$platformType` is empty (no `platform:` line in the
  consumer redirect), skip this step — the generic rules above are
  the whole rule set for that consumer.
- If a `platforms/$platformType.md` file is missing, surface that
  to the user as "the operator hasn't set up `$platformType`
  rules yet" rather than silently dropping the platform.

## A platform file's `Lang-rules:` line loads its language rule files

A `platforms/*.md` file may declare, on its own line near the top (right under
the `# Platform: <name>` heading), a directive shaped:

    Lang-rules: <a>, <b>, ...

Each name is a file under `~/AGENT-tools/lang/` written without the `.md`
suffix. Whenever a platform file that is in effect carries this line, every
listed `~/AGENT-tools/lang/<name>.md` is part of the active rule set: **read
each one now**, memorize it, and hold its rules active for the whole session —
the same always-on memorize discipline every rule file gets. Do not write or
edit code in that language under the platform without its `lang/` file loaded;
its rules bind every edit in that language here, and the platform file's own
examples assume you are following them. Skipping a `Lang-rules:` load is a rule
break, exactly like ignoring a rule inlined in the platform file itself. This
one general rule is why a platform file needs only the single `Lang-rules:` line
and no per-file loader prose.

- Read the listed files in the order given, appending each under the platform
  file's own rules.
- A listed `lang/<name>.md` that does not exist is surfaced to the user the same
  way a missing `platforms/$platformType.md` is ("the operator hasn't set up
  those rules yet"), not silently skipped.
- `Lang-rules:` only ADDS language rules; nothing a `lang/` file says replaces a
  generic rule above.

## Also load `~/AGENT-tools/os/<OSName>.md` for the host OS

When the host machine runs macOS, Linux, or Windows, additionally
read `~/AGENT-tools/os/<OSName>.md` (for example
`~/AGENT-tools/os/MacOSX.md`, `~/AGENT-tools/os/Linux.md`,
`~/AGENT-tools/os/Windows.md`) if the file exists. Treat its
content as if it were appended right under this rule. An OS file
holds platform-quirks for shell commands (`sed`, `awk`, `find`,
and similar) that behave differently across systems, plus any
other system-call-shaped guidance that varies by host OS.

- A missing `~/AGENT-tools/os/<OSName>.md` is fine; the host OS
  may not have any quirks worth documenting yet. Skip silently.
- An OS file ADDS to whatever the generic rule files say; nothing
  in an OS file replaces a generic rule. If the OS file would
  need to contradict a generic rule, write the carve-out into the
  generic rule itself, not into the OS file.
