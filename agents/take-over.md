# Taking over another agent's task

These rules cover a prompt that hands over work the user first gave another
agent. The prompt holds the user's original request to that agent, then a
separator line (`---`), then the corrections the user sent that agent about
its result. The aim is to finish the original request without making the
mistakes the corrections name.

## The part before the separator is the task

Carry out the request above the separator in full, as if the user had asked
it of you directly, at the scope it names.

- Read it in the user's own terms. A word that the request defines, such as
  a setting's value names or a range it describes, keeps that meaning in the
  code, the docs, and the tests.
- Check the working tree and the history first: the other agent's changes
  are in your tree only when you see them there. When that agent may still
  edit the same tree, ask before you change anything, since two agents
  editing at once overwrite each other.
- A message that holds nothing but the pasted block is not yet a request to
  act on it: confirm first. Once the user confirms, the rules here apply.

## The part after the separator is a checklist of mistakes

Each correction names a result that came out wrong, often with the result
that was wanted. Treat every one as a check your own result must pass, not as
a story about someone else's work.

- Reproduce each correction against your result: run the same tool, test, or
  build on the same input the correction quotes. Fix each one that still
  happens, whether your change caused it or it was there before.
- A result the correction spells out is the spec for that case: add a test
  that pins it.
- When a correction says that shared logic already handles a similar case,
  find that logic and reuse it, rather than adding a second rule that does
  the same thing for other surrounding code.
- A correction that asks a question gets its answer in the reply, with the
  evidence that settles it. One that states a belief with "I think" follows
  the "I think" rule of the shared rule base.
- A correction that clarifies the task (what a value should count, which
  range a word names) refines the part before the separator; apply it there.

## Report each correction by its own line

The closing reply walks the corrections in their order. For each one, say
whether it happened with your result before the fix, what fixed it, and the
test or run that shows it fixed. A correction that did not happen gets the
run that shows so.
