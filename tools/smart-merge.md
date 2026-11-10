# Smart Merge

Resolving a merge, a rebase, or a replay of one range onto another commit by
the Smart Merge rule. It is a named tool: a prompt that names a smart merge
asks for it, and no other prompt does, so a merge that no prompt names
follows the repository's own conventions instead.

## What to pick at a conflict

For name conflicts, pick the newer and better name, but for other conflicts,
pick additions first, then if both sides add the same thing, remove the bad
change out of the two (better kept).

## Both steps are one pass

After said addition step is done, handle removes (anything removed shall be
kept removed, unless needed by the said kept additions).

The two steps are one pass, so the merge is finished only once the additions
are in place and the removals are settled, and the work carries through the
remove step before it reports the merge as done. A report of a merge that
stands between the two steps says which step it stands at.

A removal is needed by a kept addition when that addition calls, includes, or
otherwise uses what the removal takes away; the merged unit then keeps what
both sides need. Everything else the other side took away stays away,
including code the target side still holds and nothing calls any more.

## An addition that lands twice

A change can apply without a conflict and still leave an addition twice,
because the target side already carries what the other side adds: a member
declared and defined twice, the same include twice, two copies of one
function. A duplicate is a sign of an addition step that is unfinished, not
noise to leave in place.

- Keep one copy: the better-formed of the two, meaning the declaration whose
  parameter list its callers match, the one that carries the documentation
  comment, the one written in the target's own style.
- Fold what the dropped copy has and the kept one lacks into the copy that
  stays, so no parameter, default, or overload of the two is lost.
- When the copies are identical, either one stays.
- Look over the units the change touches and the units it mirrors, once per
  declaration and definition: no include, member, or definition appears
  twice, and no `<<<<<<<`, `=======`, or `>>>>>>>` marker is left anywhere in
  the tree.
