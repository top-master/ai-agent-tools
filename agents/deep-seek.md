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

## Writing

### Write a rule as an instruction

A rule tells what to do, in the imperative, with no word that asks whether to
do it: no `if you agree`, `we could`, `you may want to`, or `let me know`.
Leave out the exchange that raised the rule and the project it came from, and
give examples that are generic and short. Use US English, keep comments out of
it, and write no em dashes.
