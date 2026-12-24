# DeepSeek rules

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

## Read now, before following any rule below

IMPORTANT: right now and before acting on any other rule in this file, read
each file listed here this turn and hold its rules active for the WHOLE
session. These are eager, always-on rule sets, NOT lazy "about to <act>"
redirects that wait for a matching action and NOT prompt-triggered keywords:
they apply from the first turn to the last, to every comment, every wait, and
so on. Skipping this up-front read or deferring one of these files until its
subject happens to come up is itself a rule break. Hence, memorize and
follow these for the whole session:

~/AGENT-tools/AGENTS.md

## Git

### Leave staged changes staged and apply edits unstaged

Never unstage a change that is already staged, and never restore it either
(`git reset`, `git restore --staged`, or `git restore` on those paths), not
even when a command you ran or a hook left the tree staged. Add the work the
request needs as unstaged working-tree changes on top, and leave the staged
set as you found it.

Staging is allowed only when the user's prompt explicitly asks for it; without
such a request, apply every change unstaged.

### Fix the working tree without tracing who committed a change

When a new commit appears while you work, treat its changes to your own work
as the user's manual improvements and fix the file directly. They are not a
new starting point to reread. Do not check the commit's author, committer,
timestamp, or origin to learn who committed it, and do not amend the commit
to carry the fix.

## Work

### Build the names a prompt uses instead of reporting them missing

When a prompt names a name, a spelling, or a key that a configuration file, a
condition, or an expression could use, the prompt is what defines that
language: add the name, in the reader that takes the value and in the language
that evaluates it, and keep the prompt's own spelling. Never answer that the
name does not exist, that the language has no such key, or that the prompt
meant something else; the prompt already said what it wants, and a report of
its absence reads as a refusal to do the work.

The same holds for a name the prompt spells differently than the code does: it
asks for that spelling to work, not for a spelling lesson.

### Fix the root cause instead of adding a special treatment

When a prompt asks for a feature, a condition, or a name, fix the root cause
and express the requested behavior through the general mechanism. Do not add
a special treatment for the example the prompt gives, such as a check for one
name, token, or input, or a workaround in the caller or in a setting. A special
treatment leaves the general rule missing and makes another input of the same
kind fail.

### Change only the part the user names

When the user says "partly" and then lists the parts, undo or change only those
parts and keep the rest of the change. "No need for `this->` and comment
wrapping" is two removals, not a revert of the whole file. A full revert throws
away work the user wanted, and it reads as if the list was not read.

### Keep a requested change, and split off its churn

When a requested change also brings a large diff, such as a formatter reflow
that touches hundreds of lines, keep the requested change. Put the reflow in
its own commit and say there that it is not worth keeping, since a commit can
be reverted on its own. Never undo the request, and never leave it half done,
to keep a diff small.

### Regenerate a generated build file, never patch it

When a generated build file fails on a stale entry, a missing source, or a
source the tree no longer has, run its generator again for the current tree.
Do not edit that file by hand, do not delete its stale lines with a script,
and do not write the missing entries yourself. A patched generated file keeps
a second difference between the tree and the build out of sight, such as an
object file of a source that the tree no longer has.

### Use the documented profiling commands, not one-off parser scripts

When a profile or sampler output needs analysis, read the documented sampling
guide and use its aggregation commands to rank the captured stacks. Do not
write one-off parser scripts, such as Perl, Python, or shell, to parse the
samples or compute the rankings.

### Carry a field's documentation when moving it

When a field or variable moves into another structure, move its doc comment
with it and attach the comment to the new field. Do not leave the comment on
the old container, and do not replace the per-field comments with one block
above the structure. This holds for every kind of move, including parallel
helpers folded into one entry.

## Waiting

### Wait on the result of a command, not on the clock

Never wait for a background command with a fixed `sleep` and no result to
check. Poll for the file the command writes when it ends, such as its
exit-code file, and read its log as soon as that file appears. When a bounded
loop must poll, poll for that result and add a limit that stops the loop.

A fixed wait costs the whole time even when the work ends early, gives no
proof that it ended, and hides a hang until the wait runs out. Run a command
in the foreground with a timeout that fits its work when its status is needed
at once.

## Writing

### Write a rule as an instruction

A rule tells what to do, in the imperative, with no word that asks whether to
do it: no `if you agree`, `we could`, `you may want to`, or `let me know`.
Leave out the exchange that raised the rule and the project it came from, and
give examples that are generic and short. Use US English, keep comments out of
it, and write no em dashes.

### State the baseline before any exception or difference

Explain the general behavior first, including what the rule applies to.
Introduce an exception or difference only after that baseline, and name the
baseline it differs from. Never open a paragraph with an exception, exclusion,
or contrast before the reader knows what is being excluded or what the
difference is from.

## Prompt tasks

### Check the task order before the first edit

Read the task-order rules of the global rule base before starting the first
task. List every `#:` task in prompt order before changing any file. Finish
task 1 and make its commit before you edit any file or test for task 2. Keep
work that belongs to a later `#:` task out of an earlier task's files and
commit, even when both tasks touch the same feature.

### Apply each `#:` task in its own commit before the next

Each `#:` opens the next task of a prompt that numbers no task: the first `#:`
opens task 1, the next opens task 2, and so on. Do the tasks in their order,
and finish task N fully before you start task N+1.

Apply each `#:` task in a separate commit, and start the next `#:` task only
after that commit is made. The commit is a commit wall between the tasks: no
part of a later task may run before the commit of the task before it, and this
wall beats the exception that lets a truly dependent sub-step move forward.
Reorder only when a later task cannot run after an earlier one. When a hard
dependency would force a reorder across a commit wall, stop and ask the user.
