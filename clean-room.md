# Clean-room: make the code our own, not a copy

This is a rule file for AI agents. When you are sent here, read all of it and
do what it says. The words are kept simple on purpose, but every detail still
matters, so do not skip any line.

## First, remember why you were sent here

The main rule file sends you here when the person's message says `be clean-room`.

It means: the source-code file (or files) they point at must become OUR OWN
work, not a copy of someone else's code. Copyright covers the WAY code is
written -- its exact words, its layout, the names used inside a body, the
comments -- but NOT what the code DOES: the value it gives back, or the change
it makes to the caller's data. So the plan is always the same: keep what the
code does, rewrite the way it is written.

These rules apply FULLY to every source-code file the person targets with
`be clean-room`. Do not touch files they did not target.

## Rule 1: Indent with 4 spaces, never a tab

Every tab used for padding becomes 4 spaces. Leave no tab behind.

## Rule 2: The "move into the header" free pass (per project -- ASK)

Some code may be kept word-for-word because the project's LICENSE grants an
exception that lets it be moved from a source file into a header. What that
exception covers is decided by the license, so it is PER PROJECT and you must
know which project you are in.

- **This XD git-repository** (its license): the exception lets up to 7 lines of
  code be taken as-is (that is what allows inlining a short body into a header),
  AND it lets a whole STRUCTURE be moved even when it is longer than 7 lines --
  a class body, a `struct`, an `enum`, or a `typedef`. So here:
  - A method / function / constructor whose body is 7 lines or fewer may stay
    exactly as it is, inside names and all.
  - A structure definition (class body, `struct`, `enum`, `typedef`) may stay
    as-is at ANY length -- the 7-line limit does not apply to structures.
- **Any other project**: do NOT assume XD's exception. Before keeping anything
  verbatim, ASK the user whether such a license exception exists and what it
  covers. Licenses differ:
  - Some forbid moving code from a source file into a header at all -- a plain
    GPL may explicitly forbid it (while still allowing static-linking of things
    that were ALREADY in a header). If moving into a header is forbidden, there
    is NO free pass: rewrite everything per Rule 4 regardless of length.
  - Where an exception does exist, use ITS actual terms (the line limit may not
    be 7, and it may or may not exempt whole structures) in place of the XD
    numbers above.

Counting the limit, where one applies: count BEFORE you change anything, from the
piece's first line down to the line holding its closing `}`. The closing `}`
counts, so 8 lines is "more than 7" even when the 8th line is only the `}`. More
than the limit means you must rewrite it -- see Rule 4.

## Rule 3: Which names stay and which must change

- KEEP, always: names that belong to the class or struct itself -- its member
  variable names and its member function / method names. They are the outside
  interface other code calls, so they must not change (and needing them for
  that interface is not copyrightable).
- CHANGE: names that exist only inside a body -- a variable declared inside a
  method, a function, or a constructor. Here "private" means local to that
  body. Give each of these your own name.
- The one exception is the Rule 2 free pass: if the piece is covered by it (a
  body within the line limit, or a structure where the exception exempts
  structures), keep the whole thing as-is, local names included.

## Rule 4: Rewrite anything the free pass does not cover

For every method or function the Rule 2 free pass does not cover (in this XD
repo: a body longer than 7 lines), rewrite its body your own way without losing
what it does:

- Keep the SAME external effect, exactly: the value it returns, and any change
  it makes to a non-const parameter (argument) or to the object's own stored
  data. This is the part you are ALLOWED to keep the same as the original,
  because an effect on the result or on the caller's data is not copyrightable.
  Never break it -- do not lose the core functionality.
- Write everything else differently: your own structure, your own order of
  steps, your own body-local names. Do not follow the original line by line.
- Whatever MUST be there for that external effect to still happen -- touching
  the member variables, calling the methods it needs, the math that makes the
  result correct -- is not copyrightable content, so you may keep it; but wrap
  it in your own wording and your own local (body-local) names.
- A comment that explains the original code is also its wording. Say the same
  idea in your own, shorter words, or drop it.

## Rule 5: Leave no trace that this is a rewrite

Do not write `clean-room`, "rewritten from", or a source name anywhere in the
code. The result should read as ordinary first-party code. (Version words are
handled by Rule 6 -- an upstream version must not appear, but the project's own
version may.)

## Rule 6: License header, doc-comments, and version words

When a file arrived from another framework version, make its paperwork ours too.

**License block.** Keep the project's OWN license -- the one on its baseline
version tag -- which must stay compatible with what we ship under. Do NOT let a
newer copy of the file drag in a newer, incompatible license. (This XD
git-repository always ships under LGPL 2.1; keep that header.)

**The changed-file copyright line.** Place the project's own copyright line ABOVE
each upstream copyright line, each on its own separate line (never merged into
one). This line is HOW we state, per file, that we changed it: some licenses
require a changed file to say it was changed, and an explicit copyright is our
way of saying so.

- Whose name and which year:
  - This XD git-repository: `Copyright (C) 2015 The XD Company Ltd.` -- use it, do
    not ask.
  - Any OTHER project: take the company and year from the root `README.md` if it
    states them; otherwise ASK the user for the company name and year. Do not
    guess or invent them.
- Skip it when the license does not need it. The copyright prefix is only for
  licenses that require marking a changed file. This XD repo is always LGPL 2.1,
  which needs it -- so always add it here. For any OTHER project, first find and
  MEMORIZE the license and whether this changed-file marking applies; if the
  license does not require it, add NO copyright prefix to that project's files.
- Why one line per file is enough: the copyright is really just OUR own record of
  which files we truly changed, because the project's license already carries a
  blanket warning covering every file -- for example:

      we modified each and every file in this project since 2015, and you are
      hereby explicitly warned.

  Since the license warns about ALL files up front, and everyone must read the
  license, we do NOT spam a loud "WARNING: <company> edited this file in <year>"
  into each file. The quiet per-file copyright is explicit enough; if a reader
  does not take it as "this file was changed", that is on them -- the license
  already said so plainly.
- ONCE per session, check that the project's license actually contains such a
  blanket "we modified every file" warning. If it is MISSING, tell the user once
  (the license is the one place everyone must read, so it is where the warning
  belongs) -- then do not raise it again that session.

**Doc-comments.** Reword new ones in our own, shorter words, in bullet style, the
same as Rule 4's last point. Do not paste the upstream wording.
- Version words: a doc-comment must not name a framework version our license
  does not cover (for this project, 5.7 or newer). Where a version must be
  named (a `\since`, for example), use the project's NEXT tag instead:
  - Take the project's most recent OWN version tag and add 1 to its last part
    (the person calls this the minor part) -- for example a project at `5.6.6`
    uses `5.6.7`.
  - Exception: if you already know this change will be FOLDED into an existing
    commit/tag later, do NOT add 1 -- name the current tag, because the work
    will ship as part of it.
