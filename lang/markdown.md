# Markdown: layout rules

The shared rule base redirects here whenever a turn is about to write or edit a
Markdown (`.md`) file. These rules keep such a file readable as plain text, in a
terminal and in a diff, not only once a viewer renders it.

## Text to paste into a website keeps each paragraph on one line

A Markdown text written to be pasted into a website's comment box (a pull
request or issue comment, a review, a release note) does NOT wrap at 80 columns,
and the table steps below do not apply to it. Such sites may render every line
break as a visible break; hence a paragraph wrapped for the terminal shows up
there as a column of ragged short lines.

- Write each paragraph, list item and table row as one line, no matter how
  long; break a line only where the rendered text needs a break.
- Keep a code block's command on one line too: a shell continuation mark at a
  line end differs between shells, and a reader may paste it into the wrong one.
- The wording rules below still apply; only the line layout changes.

## Prose follows the wording rules of `comment.md`

Markdown prose (a `README.md`, a guide, a rule file, a report) is worded the
way `~/AGENT-tools/comment.md` words comments, by the same rules:

- "Write `hence` for a consequence and `so that` for a purpose, never a bare
  `so`", and "Justify a choice with `hence`, not a dashed `-- a better fit`
  tail";
- "Keep a verb next to its object; put a condition first";
- "Name what `both`, `all` or `each` counts, right beside it";
- "In a comma-separated list, a comma only separates items";
- "Wrap a code name in backticks", the "Coined compound terms" rules, and the
  "Mappings" table;
- the first "Documentation" bullet: values written plainly, never packed into
  a form the reader has to decode.

## Keep every table line within 80 columns

A Markdown table keeps to the same 80-column limit as the prose around it. A row
that does not fit is broken at its cells, then between words, in these steps:

- Measure every line of the table, the header row and the `| --- |` delimiter
  row included; none may run past column 80.
- End every line of a row but its last with ` \` (a space and a backslash), to
  mark that the row goes on in the next line. The 80 columns include it.
- When a cell would cross column 80, end the line right before that cell's
  starting `|`, and start the next line with that `|`. The cell, and every cell
  after it, carry on from there.
- When a cell still does not fit on its own line, wrap its text at the last
  space that keeps the line within 80 columns, and keep wrapping each following
  line the same way. Keep the line break in front of the cell's `|` where it
  is, and indent each continuation line by two spaces; hence it cannot be read
  as a new cell.
- Never break a word. A word that does not fit in the room left starts the next
  line, and one longer than any line can hold stands alone on its line, the
  only line allowed past column 80.
- The row's closing `|` stays on the line of its last cell's last word; when
  the two do not fit there, they move to the next line together, never the
  `|` alone.
- A row you add or edit follows these steps; a row you leave alone keeps its
  layout.

Wrong: the row below as one line, `| <option-cell> | <description-cell> |`,
running past column 80.

Right: the second cell on its own line, then wrapped:

    | `--<option>` \
    | Turns on <feature> for every <item> that matches the given pattern; \
      an <item> that the pattern leaves out keeps its mode. |
