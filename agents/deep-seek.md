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

## Git

### Leave staged changes staged and apply edits unstaged

Never unstage a change that is already staged, and never restore it either
(`git reset`, `git restore --staged`, or `git restore` on those paths), not
even when a command you ran or a hook left the tree staged. Add the work the
request needs as unstaged working-tree changes on top, and leave the staged
set as you found it.

Staging is allowed only when the user's prompt explicitly asks for it; without
such a request, apply every change unstaged.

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
