
## Format at a glance (read this before writing any `TRACE/`)

- The first line is `TRACE/<module> <feature-or-type>: <short solution> #N,` and the
  `#N` (with its trailing comma) is the LAST token on that line -- the description
  comes BEFORE it, and NOTHING may follow it. Never write `#N: more text` or put
  the explanation after the number.
- `#1` carries the full detail (on the lines below its first line). A `#2` (and up)
  repeats the SAME first line ending in `#2,` and then must NOT restate any of
  `#1`'s detail -- read its later lines as if `#1` sits directly above, so they add
  only THIS site's own continuation (`hence we …`, `else would …`), or nothing at
  all when the relation is obvious.
- Full rules and the exact prefix grammar are below; do not stop at this summary.

We use `TRACE` prefixed comments to "mark" fixes, edits, or even call-stack, and
we use numbering whenever multiple places relate to same `TRACE` comment, where
the initial-comment (the #1) should contain the details of the `TRACE`, while
any other copy of initial-comment (like #2, #3 and so on) should
only comment one of below:

* "why" marked code is related to said initial-comment.

* "what" is following code doing for said initial-comment's sake, like "hence ...".

* Or even nothing, if marked code's aim is explained enough in said initial-comment.

So a #2 and up gets ONLY its first line when it does the same thing as #1 and
the relation is obvious -- do not repeat #1's detail there. Its second line and
beyond is reserved for pointing out why THAT location additionally relates: what
extra action it takes or modifies because of #1, like `hence we XYZ:`. When the
relation is obvious the #2 (and up) earns no `hence ...` and gets just its first
line.

The #1 is a special comment: place it at the ROOT CAUSE of the issue when there
is one. When there is no single root cause -- each site independently hits the
same issue -- place #1 at the MOST COMMONLY USED location, the one a reader is
most likely to open, so the full details sit where they will most often be
found. (For example, of the dbus tools `qdbusxml2cpp` is used far more than
`qdbuscpp2xml`, so its `.pro` holds the #1.)

## `TRACE/` is a marker, not a doc-comment

A `TRACE/` comment records that an edit or fix happened at this spot -- it does
NOT document what the nearby symbol is or does. So never turn a method's,
field's, class's, or file's doc-comment INTO a `TRACE/`, and never let a
`TRACE/` stand in for the doc-comment a symbol should carry. The two are
different jobs: the doc-comment says what the thing is for, a `TRACE/` says why
this edit landed here. When a documented symbol also needs a trace marker, keep
its doc-comment intact and add the `TRACE/` as its own separate line about the
fix -- do not fold the fix note into the doc-comment, and do not overwrite the
doc-comment with the fix note.

## Do NOT `TRACE/`-mark a method's call sites / usages

Numbering (`#2`, `#3`, ...) is for related fix sites a tool can NOT already link
for you -- independent spots that share one root cause yet do not reference each
other (two unrelated slots hit by the same null, say). It is NOT for enumerating
the callers of a changed method. An IDE already finds every call of a method
through "find usages" / "find callers", so tagging each `foo()` call with a
`TRACE/` is pure noise. Mark the DEFECT and the genuinely-scattered sites of the
fix; leave ordinary usages of a well-named symbol to the IDE. If the only thing
tying two sites together is "one calls the other" or "both call the same
method", that link is already IDE-traceable and earns no `TRACE/`.

## Prefix format

The `TRACE/` prefix names the MODULE that contained the issue, then a space
separates that path from a description of what part of the module was wrong,
like:
```
TRACE/module-name feature-or-type: short info of what was wrong or got fixed #1,
```

So `module-name` is the module that actually held the problem — not some
unrelated module the fix merely touches or uses — and `feature-or-type` names
the part that was wrong, not the fix you added. Naming a blameless module, or
naming your own fix as if it were the defect, makes the `TRACE` a lie.

Name the `feature-or-type` as the concept a reader knows, in plain words, not
as the exact class that one of the sites happens to sit in:

- Leave out what the module name already says: under `TRACE/<module>`, a class
  prefix that repeats the module (the module's own name glued to the front of
  each of its class names) adds nothing.
- Leave out implementation details of the name: a `Impl`, `Private`, `_p` or
  `Base` part, and whether a site sits in the abstract class or in one of its
  implementations. The feature is the same either way.
- Join a coined two-word concept with a hyphen, as `comment.md` asks (an
  `<object>-<role>` pair such as `request-queue`, `cache-entry`, or
  `socket-buffer`).
- A class name stays when the class itself is the feature, and no plainer word
  names it.

When the code has no module name of its own, concat the related module with
what the project is for that module, as `related-module/project-kind`. For
example, the dbus command-line tools are not a module themselves, they are the
TOOLS of the `dbus` module, so the path is `dbus/tools`:
```
TRACE/dbus/tools cross-compile: linked the native host Qt, not the bootstrap #1,
```
Here `cross-compile` is the `feature-or-type`: it may name the build mode or
scenario the issue lived in, not only a code feature or a type.

When an issue spans DIFFERENT modules, no single module name is honest for every
copy; use the "Link to file syntax" below instead of numbering.

The short description on the first line should just mention the SOLUTION, since
the next lines already give the full details, like:
```
TRACE/dbus/tools cross-compile: link to cross-target's bootstrap lib #1,
instead of host's Qt libs ...
```
The `#N` part must always stay on the first line and is never allowed to fall
to the next line. Ignoring the 80-column rule is allowed for the first line
only; even so, prefer keeping that line short, for example by using a shorter
description.

**Numbering example:**
```
# TRACE/qmake improve: fake-loads set `fake_pass` in `CONFIG` #1,
# where fake-load happens if script's pre-included from build directory
# (if ever, like for `.qmake.[super|conf|cache]` files).

// ... imagine lots of code or even different file ...

// TRACE/qmake improve: fake-loads set `fake_pass` in `CONFIG` #2,
// hence need to remember fake-loads here, like:
```

**Note** that `mkspecs` are sometimes considered as part of `qmake`, else could use "Link to file syntax" shown below.

## Link to file syntax:

In cases that the issue happens across multiple modules (like #1's module is
corelib and #3's is dbus), a numbered initial-comment would be hard to find, so
we out-source the #1's description into an external file in the
`$projectRoot/docs/TRACE` or `$projectRoot/doc/TRACE` folder (depending on what
folder already exists). Then, instead of numbering, every related site -- for
example both the `corelib` and the `qmake` sources -- carries the same reference
to that file, like:
```
// TRACE/corelib #logs; manually flush.
```
Which means you should search for the `logs; manually flush.md` named file in
that TRACE folder, then read said file's contents for the details. **Note** how
the comment has a `#` character before the file-name and uses a semicolon
instead of a colon.
