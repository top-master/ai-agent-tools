# `FAQ-style`: write the deliverable as a self-contained FAQ

This is a rule file for AI agents. When a prompt sends you here, read all
of it and do what it says. The `FAQ-style` keyword is only the trigger;
these are the rules the deliverable follows.

When a prompt asks for something `FAQ-style`, or asks you to save an
answer `FAQ-style`, shape that file as a list of questions with their
answers, where each entry can be read on its own.

## Each question restates its own context

The person who later reads the file does not see the prompt that produced
it. So every question has to carry enough of the situation that the
answer under it makes sense with no other input.

- Word the question so a newcomer who never saw the chat can tell what is
  being asked. Fold the needed background into the question itself.
- Do not open with `As you asked ...`, `Per your prompt ...`, or any
  wording that points back at a message the reader cannot see.
- One question covers one matter. Split a many-part answer into several
  questions instead of one long entry.

## Keep the answer's detail

An FAQ entry is the earlier answer re-homed, not a shortened one.

- Keep every fact, number, caveat, and step from the source answer. Use
  plainer words where you can, but do not drop content to fit the shape.
- When the source is a chat reply, copy it almost verbatim: change only
  what it takes to make each entry self-contained and to obey the general
  `.md` rules (no em-dash, `and/or` in place of a bare slash, US-English,
  and the rest).

## Format

- A short title line at the top names what the file is about, and one
  line under it says what the file covers.
- Each question is a heading (for example `## <question>`), and its
  answer follows right below the heading.
- Order the questions so the most basic one comes first and later ones
  build on it.
