# Comment and doc-comment rules

Rules for writing and editing comments and doc comments of every form
(`//`, `///`, `/* */`, `/*! */`, `/** */`) and the doc comments on files,
classes, methods, fields, and variables. This is a `Read now` file: AGENTS.md
loads it at the start of every session and its rules are active session-wide,
so apply them to every comment and doc comment you write or edit, from the
first turn onward, without waiting for any redirect to fire.

## Run these as a FINAL PASS, not only inline

Apply these rules as you write, and then run ONE dedicated final pass. That pass
fires EXACTLY ONCE, at whichever of these comes FIRST -- because both mean the
agent is done:

- it is about to `git commit`, or
- it is about to hand the turn back to the user (end of turn / your reply).

Whichever happens first triggers the single pass; do not run it again for the
other. In it, walk every comment you wrote or edited this run and re-check each
one against every rule below: it sits on its own line above the code, starts
upper-case, ends with a period, never trails at the end of a code line, wraps
every code name in backticks when it is a plain comment (`//`, `/* */`, `#`; see
"Wrap a code name in backticks"), names the module not the built artifact,
exposes no prompt/task/provenance, uses doc-comment syntax rather than a plain
`//` block when it documents a symbol, joins a cause to its effect with `hence`
and a purpose with `so that`, never a bare `so` (search the comments you touched
for `so` and `hence`), and -- on a header
declaration whose symbol a source file defines -- is not present at all (that
documentation lives on the definition in the source).

This last pass is deliberate insurance. While writing, it is easy to (a) slip
into the surrounding file's comment style -- which may itself break these rules,
hence it is never the authority for a comment you author -- or (b) treat
comments as an afterthought behind the logic. Six slips in particular survive
the inline attempt and are only reliably caught by this final sweep: a trailing
comment, a provenance leak, a `so` where `hence` belongs (or a `hence` where
`so that` belongs), a bare code name in a plain comment, a plain `//` block
where a symbol wants a doc-comment, and a comment left on a header declaration
that a matching source file defines. Fix
ONLY the comments you authored or touched; never sweep a file's pre-existing
comments (see the "do not sweep untouched" carve-outs below).

## Documentation

- **Never encode information ambiguously in any human-readable text —
  console / log output, inline comments, and doc comments alike. Write
  values plainly and self-describing so the reader needs no decoding.**
  A packed form like `144/802` reads as a fraction; instead say what each
  number is, e.g. `144 suites passed, 802 tests passed`. Avoid
  slash-separated or otherwise compressed notations, unexplained
  abbreviations, symbol shorthand, and any "X/Y" pairing where the two
  sides are different quantities — spell out the meaning every time.
- Keep this file and code comments wrapped to 80 columns at most. This limit
  wins over any "make it a single-line comment" request: "single line" means
  condense to one logical comment, not one physical line running past 80
  columns — when the condensed text would overflow, wrap it onto two (or more)
  lines. Two tidy lines beat one over-long line.
- Start class and method doc comments with one short action word or
  verb-led phrase that says what the code does.
- Prefer describing wording such as `Parses ...`, `Builds ...`, or
  `Renders ...` over command wording such as `Parse ...`,
  `Build ...`, or `Render ...`.
- Treat `Builds ...` as fine and often the best choice for doc comments
  on code that computes, assembles, derives, or returns plain values or
  models.
- Do not swap that value-building wording for
  `Reports ...` unless the code really reports, publishes, emits,
  logs, uploads, or otherwise tells something outside about it.
- Avoid vague openers such as `Returns ...`, `Gets ...` in doc
  comments when a more exact action explains it better,
  and avoid short label comments such as `Id value.` or
  `Phone value.` or `... used by this scope.`.
- When a comment names a versioned library module, use the module's
  real, unversioned name, not the built-file name that carries a version
  digit — write `QtCore` / `QtGui` (the module), not `Qt5Core` / `Qt5Gui`.
  The version digit belongs to the built artifact, not the module idea, so
  baking it into a module reference dates the comment. One carve-out: when
  the text points at a real on-disk file or file path — including a path
  shown as a teaching example — keep the versioned name, since that is the
  file's own name (`Qt5Core.dll`, `libQt5Gui.a`, `/usr/lib/cmake/Qt5Core`).
  Rule of thumb: "the QtCore module" / "compiled into QtCore" drops the
  version, but "links `Qt5Core.dll`" / "installed in `/lib/cmake/Qt5Core`"
  keeps it. The code-side twin — never open-code such a lib name in a build
  file — lives in `platforms/qt.md`.
- Let base classes, abstract members, and shared contracts carry the
  general docs for what one callback or method returns.
- In implementations, overrides, and subclasses, document the exact
  reason for the returned value or the specific behavior done there
  instead of repeating the shared base-class contract text.
- Inside methods, getters, setters, and other runnable bodies, do not
  add doc comments to local variables.
- In those bodies, split up non-trivial logic with plain `//`
  comments that say what each section does.
- Use those plain comments for the section itself, not one comment per
  local variable.
- Prefer section comments such as `Generates output path`,
  `Checks if the file already exists`, `Stores file`, and other
  step descriptions that explain what the section does.
- Do not merge separate steps into one section comment.
- If one block normalizes data and the next block saves it, use two
  comments such as `Normalizes input` and `Stores file` instead of one
  combined comment covering both steps.
- Never rewrite or replace human-written local and/or logic section
  comments just to make them sound more AI-written or uniform.
- If an existing local comment already explains the logic well, keep it
  as-is; do not rewrite its grammar either.
- Write a section divider/banner as `// MARK: <label>.` -- a short label
  after `MARK:`, ended with a period -- NOT as an ASCII rule padded with
  dashes like `// ---- <label> --------------------`. The `MARK:` form is
  a clean, tool-recognized section marker; drop the decorative dashes (and
  any `====`/`****`/box-drawing variants) entirely. This governs the DIVIDER
  form only; the label still follows the section-comment rules above (say
  what the section does, don't merge separate steps). When you touch code
  that still carries a dashed-rule banner, convert it to the `MARK:` form.
- When you change code that sits under or beside a human-written local
  and/or logic comment, keep that comment's meaning intact
  unless the task itself needs a real behavior change there.
- If a human-written local and/or logic comment truly conflicts with
  the current user prompt, the needed code change, or the new behavior,
  change that comment only as much as it takes to clear the conflict.
- Only fix spelling in an existing human-written local comment when the
  misspelling is clear enough to be worth flagging.
- Before you list `**Spelling:**` items, read the project's IntelliJ
  spelling dictionary files when they exist, such as
  `.idea/dictionaries/*.xml`, and drop words already accepted there.
- If no IntelliJ project dictionary exists, treat the project as having
  no custom spelling allowlist instead of guessing one.
- At the end of each run, if any human-written comments look
  misspelled, ask in the UI/prompt whether they really are
  before changing them in a later pass.
- Do not quietly skip that spelling prompt just because the same human
  comment was otherwise kept by the rules above.
- If a likely misspelling stays unchanged on purpose, still list it
  under `**Spelling:**` with the exact suspicious word and file link.
- Show that spelling prompt under its own standalone bold header
  `**Spelling:**` so it stays easy to spot in the UI.
- Don't misplace doc comments and/or comments, for example, they should
  NOT sit after modifiers, decorators, or annotations attached to the
  symbol they describe. See the stack's `platforms/$platformType.md`
  for the exact modifier/decorator vocabulary that applies.
- When documenting spec helpers, explain the test scenario, the
  assertion goal, the reuse case, and any non-obvious setup detail
  instead of leaving short label-like comments.
- When a test or source comment says agents should not narrow a check,
  keep that coverage as wide as it is and fix the underlying code or
  docs instead.
- Keep every comment — doc comments, block comments, and inline `//`
  comments alike — in plain everyday language. The same goes for
  reader-facing prose docs such as `README.md` files and other
  Markdown notes written for people: word them in the simplest
  everyday terms that still keep every detail, and lean even simpler
  there than in code comments, since such a doc is often the first
  thing a newcomer reads. Do not reach for
  lawyer jargon, bureaucratic phrasing, or rare high-register
  vocabulary (for example `aforementioned`, `heretofore`,
  `notwithstanding`, `pursuant to`, `hereinafter`, `whilst`,
  `inasmuch as`, `forthwith`); pick the shorter common word
  instead. Simpler wording must never drop a detail: say the same
  thing with smaller words, do not say less. Two carve-outs apply:
  - Well-known tech-stack terms and proper names that have no
    plain-word stand-in keep their normal form — `DTO`,
    `Mutex`, `OAuth`, `gRPC`, `WebSocket`, and similar names of
    standards, protocols, patterns, libraries, or data shapes.
  - When the code symbol being documented (variable, method, class,
    field, type, etc.) is itself named with one of those harder
    words, the comment may use that same word only to point back
    at the symbol — for example a `{@link aforementionedToken}`
    cross-reference or a back-tick reference like
    `` `pursuantToCallback` ``. Outside that linking,
    rewrite the nearby prose in plain words.
- Never name files the user mentioned in a prompt — for example
  pasted paths like `./todo/e.log`, `./todo/orch.log`, `./todo/e2.log`,
  prompt drafts, or any other one-off artifact the user shared just to
  drive the current turn — inside source files (doc comments, `//`
  comments, runtime strings, log messages, fixture descriptions,
  etc.). Two carve-outs:
  - The file IS git-tracked at the moment you write it (`git ls-files`
    returns it). A tracked path is part of the repo's documented
    surface; an untracked or gitignored path is a passing note
    that rots the comment as soon as the user moves on.
  - The user clearly asks the comment to point at that path.
    Without one of those carve-outs, word the comment around what
    the code sees or why it acts ("future failures of this
    assertion", "the diagnostic dump above", "the test's stderr"), not
    the throwaway log the user happened to share this turn.

### Removing the comments of a symbol removes its doc-comment only

When the prompt asks to remove (or drop) the comments of a symbol (a function,
a class, a variable, and the like), remove its doc-comment, the block above the
symbol that describes it, and nothing else:

- Keep the inline and inner comments in the symbol's body, the ones that
  explain how its logic works. Remove those only when the prompt targets them,
  for instance by saying "and inline comments" or similar, or by describing
  which comments it means.
- Never remove a comment after the symbol: only the comments before it may
  talk about it. A comment after it needs a double check of what it describes
  first, as it usually belongs to the code that follows.

### Orphan comments — never leave a doc-comment stranded

A doc-comment / leading `//` block must sit right above the
exact member, statement, or section it describes. When a member
moves, gets renamed, gets deleted, or gets re-added further down
the file, the comment that introduced it must move with it. A
comment left above a different member (or above blank space)
becomes an orphan — a quiet lie about what the next symbol does.

Patterns that count as orphans and must be fixed in the same commit
that causes them:

1. **Two doc-comments back-to-back with no code between them.**
   `*/` on one line and `/**` on the next (or only blank lines
   between) means the first doc has no target.
   Either delete the stale doc or move the misplaced member back
   under it. Same for `//` blocks: a paragraph of leading `//`
   lines, a blank line, then another `//` paragraph with the real
   member underneath, leaves the first paragraph stranded.
2. **A doc-comment with a blank line between it and its member.** Doc
   comments must be stuck to the member (no blank line, no decorator
   added after the doc — decorators go _above_ the doc when the
   doc still describes the member). A blank line between `*/` and
   the `methodName()` / `fieldName:` / `class Foo` declaration means
   the doc looks orphaned even if compilers still tie them
   together.
3. **A `//` section header pointing at the wrong block.** A
   "Helpers" / "Refresh handlers" / "Computed getters" banner
   sitting above an unrelated statement (because the helpers it
   named were moved or removed) is an orphan banner. Either
   move the banner back above the matching block or delete it.
4. **A copy-pasted doc-comment left behind after an extraction.** When
   a method body splits into helper methods, the original doc-
   comment must follow the public entry point that still describes
   the whole behavior; the helpers get their own purpose-
   specific comments. A copy of the original doc sitting above
   a private helper that does only one slice of the work is an
   orphan.

How to spot them while you work: after any edit that adds, deletes, or
reorders class members or top-level statements, scan the diff for
two `/**` opens (or two leading `//` paragraph starts) in the
same hunk with no code between them. That is the clear orphan
sign; fix it before you commit.

The one real exception is a file-level / module-level doc
block at the very top of the file (before any imports or
other code) that describes the file itself. Mark it clearly with
a `@file` or `@module` tag so readers and scans can tell it apart
from a misplaced symbol-level doc; without that tag a future
extraction will see the bare `/** ... */` block followed by the
first symbol's `/** ... */` and fairly suspect an orphan.

When you spot an orphan in code you are touching for other
reasons — even if you did not make it — fix it in the same
commit. Orphan comments rot fast: every future reader has to
double-check whether the comment really belongs to the symbol
below it, and trust in the nearby docs drops.

### Comments mixing intent and detail — structure

When a comment — in any of its forms (`//` single-line, `///`
triple-slash, `/* ... */` block, `/*! ... */` banner block, or
`/** ... */` doc block) — has to explain both the big-picture purpose
and the reasoning behind it, start with a short but complete line
about the purpose, then a blank separator line in the same comment
shape, then the detailed reasoning below it.

The separator is whatever an "empty line" looks like in that
comment's syntax: `//` alone for `//`, `///` alone for `///`, an
empty line inside a `/* ... */` or `/*! ... */` block, and ` *`
alone inside a `/** ... */` doc block. The rule is the same in
every case — only the visible marks differ.

- The opening line must explain the _intent_ — what the code does and
  why, in plain terms a reader can get without first working through
  magic numbers, scan-window math, how it works, failure modes,
  identity, or location.
- Move magic-number reasons, edge-case notes, how-it-works
  details, cross-file coordination notes, and "where does this thing
  live / what is it called" identity facts below the blank
  separator, never into the opening line.
- The opening line must answer "what problem does this solve" first.
  Sentences that start with "Lives in...", "Imported from...",
  "This is the X that...", or any other wording that opens with the
  identity, location, or shape of the thing belong below
  the separator, never as the opener.
- A reader who stops after the opening line must already know why the
  code exists; the block under the separator only answers follow-up
  questions like "why this exact constant", "what does this guard
  against", or "where is the implementation".

**Bad** — opens with the magic number, hides the purpose:

    // Offset by 200 per Jest worker: `findAvailablePort` scans up
    // to 100 candidates, so a smaller stride lets neighbouring
    // workers' scan windows overlap and occasionally hand back the
    // same port — racing two app spawns onto one socket.

**Good (`//`)** — opens with intent, empty `//` separates the detail:

    // Offset the port range per Jest worker to keep parallel
    // `yarn test` runs from racing each other on the same port
    // number while binding.
    //
    // The 200-port stride matches `findAvailablePort`'s
    // 100-candidate scan window so neighbouring workers cannot
    // overlap; a sibling app uses the same stride at base 3300,
    // giving each Jest worker a private 200-port slice.

**Good (`/** ... */`)** — same shape, empty ` *` separates the detail:

    /**
     * Offset the port range per Jest worker to keep parallel
     * `yarn test` runs from racing each other on the same port
     * number while binding.
     *
     * The 200-port stride matches `findAvailablePort`'s
     * 100-candidate scan window so neighbouring workers cannot
     * overlap; a sibling app uses the same stride at base 3300,
     * giving each Jest worker a private 200-port slice.
     */

The same shape applies to every supported comment form — `//`,
`///`, `/* ... */`, `/*! ... */`, and `/** ... */` — even when no
example is shown for that exact form: pick the separator mark
that matches the surrounding comment syntax and keep the rest of
the structure the same.

When you find a break of this in any comment you are touching —
purpose buried under detail, or no blank separator between intent
and reasoning — rewrite it into the
opening-then-separator-then-detail shape in the same change.

### Do not narrate a bug you are removing in the same change

A comment describes what the code does now and why — not the history of
defects fixed to get there. When a change fixes a problem, do not leave a
comment in the fixed code that recounts the old broken behavior, the
symptom it caused, how it was found, or the wrong approach you just
replaced. After the fix that behavior no longer exists, so such a note
only spends the reader's attention on a problem the code no longer has.

Write the comment about the CURRENT design: what the code does and why
this approach is the right one. If a past pitfall is genuinely worth
warning about — because a plausible future edit could bring it back —
state it as a short forward-looking caution, not as a story of what used
to be broken. A caution names the wrong move and its consequence in one
breath ("assemble with the toolchain's own assembler, not make's built-in
`.s` rule, which would call the host `as`"); it does not recount a bug
hunt.

**Bad** — narrates the removed bug, its symptom, and the old approach:

    // This used to generate the .s at qmake time with system(perl),
    // which on a fresh tree could crash qmake on exit; a make rule now
    // builds it instead, so that no longer happens.

**Good** — describes only the current design, with a forward caution:

    // Each .s is built from its .pl by its own make rule, so it need
    // not exist at qmake time.

The same rule forbids describing code by contrast to a version or change
the reader never saw. Relative qualifiers — "raw", "unchanged", "the plain
X", "the original", "still" — presuppose some OTHER X to compare against;
when only one version stands in front of the reader, the qualifier points
at nothing. Most often it points at an edit you made and reverted within
this same run: that churn never reached the reader, so calling what
survived "unchanged" or "raw" narrates a change that, to them, never
happened. Name what the code IS and does, not what it is "unchanged
relative to".

**Bad** — "raw, unchanged" implies a modified twin that never existed:

    # A non-binary path has real line history, so it delegates to the
    # raw, unchanged blame-log.

**Good** — says only what it does:

    # A non-binary path has real line history, so it delegates to
    # blame-log.

When you meet such narration — a removed bug, or a contrast to a version
the reader never saw — in a comment you are touching, whether you wrote it
earlier in the same run or not, cut it back to the current design in the
same change.

### Do not comment what the compiler already enforces

If writing the code any other way would fail to COMPILE, do not add a comment
explaining why it is written this way. An access barrier that forces you to route
through a particular accessor (a `private`/`friend` member you cannot reach
directly), a type that forces a specific call form, a `const`/`override`/return
type the compiler checks -- the compiler already rejects the alternative, so a
note like "done through X because otherwise it won't compile" or "we go via the
accessor because this class is not a friend" only restates what any attempt to do
it differently is instantly told by the build. It spends the reader's attention
on a rule they cannot break.

Comment instead the reasons the compiler does NOT check: why a `reinterpret_cast`
is safe (a layout guarantee), why an ordering matters at run time, a precondition
a caller must uphold, a gotcha a future edit could reintroduce.

**Bad** — explains an access rule the compiler enforces anyway:

    // d_ptr is reached only through Base::d_ptr_from() -- the base's
    // friend-privileged accessor -- so this subclass needs no friendship
    // of its own.
    Base::raw(reinterpret_cast<Scoped *>(&d_ptr_from(owner))) = p;

**Good** — comments only the unchecked correctness point (the raw cast's safety):

    // d_ptr_from() hands back the same slot, as a layout-equal type;
    // reinterpret it back for raw().
    Base::raw(reinterpret_cast<Scoped *>(&d_ptr_from(owner))) = p;

### Do not expose the prompt or the code's provenance in a comment

A comment says what the code does and why. It never says where the code
came from. So a comment does not name:

- the task or prompt that asked for the code, or that anyone asked at all;
- another project, repository, or file the code was copied, ported, or
  moved from;
- another symbol the code was modelled on;
- an option the discussion turned down.

The reader sees only the code in front of them. They never saw the
conversation or the other codebase, so those names tell them nothing, and
they go stale the moment the other side changes.

#### Code moved into another repository

When code moves from one repository into another (for example, from an app
into the shared framework or library it builds on), write every comment
for the NEW home. The moved code now serves every user of that repository,
so:

- Drop every word that names the old repository, its project, its files,
  or its product (`this tool`, `<app>'s build script`, `moved from <repo>`).
- Rewrite a comment that only made sense in the old place into the
  general case it now covers (`the app keeps an older library` becomes
  `an app keeps an older library`).
- The destination's commit message follows the same rule: it says what
  the change adds, not where it was taken from. Only the source
  repository's own commit, which deletes the code, may say where it went.

**Bad** -- the framework's comment still names the app it came from:

    # Moved from <app>'s .pro: relink <app> when its static libs change.

**Good** -- describes the behaviour for any user of the framework:

    # Name each static library as a link input, so a rebuilt library
    # relinks every app that uses it.

This matters most when a change copies a block from another project,
even a licence-compatible one. Describe the behaviour that block gives
THIS program; never label it as copied, "verbatim from <project>",
"ported from the <name> client", or "the <platform> half added on top".
Attribution a licence requires belongs in the file's licence header or a
NOTICE file, not in inline comments.

**Bad** -- names the source and how the code was assembled:

    // Verbatim from the <project>'s <feature> check.
    // The <platform> half added on top.

**Good** -- describes only what each branch computes:

    // <platform>: the process token carries an elevation flag.
    // On <other-os>, uid 0 is the equivalent of an elevated token.

When you meet such provenance narration in a comment you are touching,
from this run or an earlier one, cut it to a functional description in
the same change.

This holds just as hard when the model lives in THIS codebase. A prompt
that tells you to base one symbol on another -- "copy the behaviour of
X", "mirror X", "give it X's logic", "same as X but ..." -- is handing
you scaffolding, not comment content. The resulting comment describes the
behaviour on its own terms and MUST NOT name X as the model or source
(`mirroring X`, `like X but ...`, `X-style`, `same as X's ...`): naming X
both leaks the prompt that produced the code and advertises a copy-paste
that does the reader no good. The sole exception is a prompt that
explicitly asks for the source to be named.

**Bad** -- names the symbol it was modelled on:

    /// Clears the before bits and sets the after bits, mirroring
    /// Foo::replace but with the race-safety of Foo::append.

**Good** -- states only what it does:

    /// Atomically clears the before bits and sets the after bits in one
    /// lock-free, race-safe update.

A comment also must not record the DECISION the prompt reached -- the
alternative you were told to drop, the objection the user raised, or the "do
it this way, not that way" the discussion settled on. A surviving choice
written as a justification AGAINST the rejected one -- a trailing
"..., not <the rejected approach>" clause, or a reason that exists only to
argue the choice beats a path never taken -- leaks that a discussion happened
and defends against something the reader never saw. State only what the code
does now; drop the "not <X>" contrast and the defence behind it. This is the
provenance twin of the removed-bug rule above: that one bans narrating a
defect you fixed, this one bans narrating the option the prompt made you
reject.

**Bad** -- defends the choice against the rejected alternative:

    // Return the cached value, not a fresh fetch as first proposed, since a
    // refetch here would double the round-trips.

**Good** -- states only what the code does:

    // Return the cached value to avoid a second round-trip.

### Wrap a code name in backticks

In a plain comment, which is every comment that is NOT a doc-comment (`//`,
`/* */`, `#`, and the like, inside a body or anywhere else), each name FROM
THE CODE goes in backticks: a function, method, class, type, field, variable,
macro, enum value, constant, data tag, or namespaced symbol. Write
`parseHeader()`, `Cache::Miss`, `retryCount`, `tst_Widget::run(<tag>)`, never
a bare parseHeader() / Miss / retryCount. No doc generator reads a plain
comment, hence the backticks are the only thing that marks a name as code
there, with or without a trailing `()`.

- Decide by the comment's syntax alone: a `//` or `/* */` comment is plain,
  whatever it sits above, and every code name in it gets backticks. Only
  `///`, `/*!` and `/** */` are doc-comments.
- A name that a section comment, a TRACE line, or a short aside mentions in
  passing still counts, and the same holds for a name the comment shares with
  the line below.
- A plain English word that merely coincides with a symbol name stays
  unquoted: backtick the token only when you mean THE source identifier.
- Paths, URLs, and fenced code blocks keep their own formatting; this rule
  is about inline symbol names sitting in prose.
- When you touch a comment that names a symbol bare, add the backticks in
  the same change.
- In a doc-comment the opposite holds for the names the doc generator can
  link: they stay bare (see "In a doc-comment, leave a name the doc generator
  links bare"). That exception never reaches a plain comment.

### Comments go above the line, start upper-case, and end with a period

Put a comment on its own line, right above the line it talks about.
Never put a comment at the end of a line of code. When a note belongs to
one statement, the note goes on the line before that statement, and not
trailing after it.

The first line of a comment must start with an upper-case letter, and
the last line of a comment must end with a `.` (a period). This holds for
every comment shape: `//` single-line, `///` triple-slash, `/* ... */`
block, `/*! ... */` banner, and `/** ... */` doc block.

Wrong, because the comment sits at the end of the line, starts
lower-case, and has no period:

    return undefined; // receiver not ready yet, stay quiet

Right, because the comment is on its own line above, starts upper-case,
and ends with a period:

    // Receiver not ready yet, so stay quiet.
    return undefined;

When a comment spans many lines, only the first line needs the upper-case
start and only the last line needs the closing period; the lines in
between just carry the rest of the sentence.

When you touch a comment that breaks this rule (trailing at the end of a
line, starting lower-case, and/or missing the closing period), fix it in
the same change.

### A compatibility alias carries one fixed comment, byte-for-byte

When you rename a function, method, or macro but keep the OLD name as a thin
inline alias that only forwards to the new one -- done purely so existing
call sites keep compiling -- annotate that alias with this exact line and
nothing else:

    // Historical spelling kept as alias to be compatible.

Use it verbatim every time, so every such alias reads identically and a
plain `grep` for the line finds all of them at once. Do NOT reword it per
site (no "so call sites need no churn", no naming the new symbol, no "thin"):
the whole value is that the marker is byte-for-byte identical everywhere it
appears.

Exception: when the prompt asks to obfuscate the change or to leave no trace
of the rename, omit this comment (and any other tell-tale of the alias)
entirely -- a fixed, greppable marker would defeat that intent.

### Justify a choice with `hence`, not a dashed `-- a better fit` tail

When a comment states a choice and then says why it is the better one, do
NOT tack the reason on as a dashed afterthought — `... -- a better fit for
a PTR row.`, `... -- the cleaner option`, and similar. That trailing
`-- ` clause is ugly, and the `a better fit for X` filler gets written
again and again across a codebase. Fold the reason into the sentence with
`hence` (see "Write `hence` for a consequence and `so that` for a purpose"
below).

Wrong, a dashed justification tacked on the end:

    // 1.1.1.1 reverses cleanly to one.one.one.one -- a better fit for a PTR row.

Right, the reason carried by `hence`:

    // A PTR row needs a matching reverse record; hence 1.1.1.1, which
    // reverses cleanly to one.one.one.one.

When you touch a comment that ends in such a dashed `-- a better fit`-style
tail, reword it this way in the same change.

### Write `hence` for a consequence and `so that` for a purpose, never a bare `so`

In every comment, doc-comment and project doc (a Markdown file or any other) you
write, a clause that follows from the one before it is joined by what it is to
that clause: a consequence takes `hence`, a purpose takes `so that` (or `to`).
A bare `so` (`X, so Y`, `X; so Y`, a sentence starting `So`) is never the join;
it reads as a loose, spoken aside, and hides which of the two it means.

- Consequence: Y happens because of X, while X was not done for Y. Write
  `X; hence Y` or `X, hence Y`.
- Purpose: X is done in order for Y to happen. Write `X so that Y`, or name the
  purpose with `to` (`do X to make Y ...`). Never `hence` there: it would say
  that Y merely follows from X, where the comment means that X exists for Y.
- To tell the two apart, put the words in place of the join: when "because of
  that" fits, it is a consequence; when "in order that" fits, it is a purpose.
- `so` as an intensifier (`so many`, `so long`) is a different word and stays.

Wrong:

    // The parent swaps the file when APP_ENV is set, so `.env` never loads.
    // Does nothing; hence parent::bootstrap() loads the root `.env`.
    // Reports it and leaves the port unbound, hence the test sees a refusal.

Right:

    // The parent swaps the file when APP_ENV is set; hence `.env` never loads.
    // Does nothing so that parent::bootstrap() loads the root `.env`.
    // Reports it and leaves the port unbound so that the test sees a refusal.

Before ending a turn or committing, search every comment you wrote or edited
for the word `so` (and `So`), and rewrite each hit that joins two clauses; check
each `hence` as well, and turn it into `so that` where the clause is a purpose.
It is the slip this rule exists for: the word comes naturally while drafting.

### Keep a verb next to its object; put a condition first

In every comment, doc-comment and Markdown doc (any `.md` file) you write, a
clause reads subject, verb, object, with nothing wedged between the verb and
its object (or between the subject and its verb). A condition or aside
placed there, such as `without <x>`, `when <y>` or `on <z>`, makes the
reader hold the verb through it, and the commas around it read as a pause
that breaks the clause. Put the condition at the start of the sentence, or
after the object when it is short.

Wrong:

    // A cache keeps, without a key, the last value it read.
    // The loader builds without a manifest the default set.
    // The parser, on a bad token, stops.

Right:

    // Without a key, a cache keeps the last value it read.
    // The loader builds the default set without a manifest.
    // On a bad token, the parser stops.

- An aside that belongs to a noun (`a widget (such as <name>)`, `a store, such
  as <name>,`) stays right after that noun; only the gap between a verb and its
  object, or a subject and its verb, closes.
- Adding a qualifier to an existing sentence is where this slips in: restructure
  the sentence around the new condition instead of dropping it in place.
- When you touch a comment that splits a verb from its object this way, rewrite
  it in the same change.

### Name what `both`, `all` or `each` counts, right beside it

In every comment, doc-comment and Markdown doc (any `.md` file) you write,
a counting word (`both`, `all`, `each`, `every`, `either`, `neither`,
`none`) carries the noun it counts right before or right after it: `both
variants`, `all platforms`, `each project`. A bare counting word leaves the
reader to guess which set it counts, and once a sentence mentions two sets,
the guess goes wrong.

- `both` counts exactly two things. For three or more, name them with `all`
  plus the noun (`all platforms`); swapping a bare `both` for a bare `all`
  leaves the same guess.
- When the noun was named just before, repeat it rather than leave the counting
  word bare: `both variants` again, not `both`.
- When you touch a comment with a bare counting word, add its noun in the same
  change.

Wrong:

    # Builds both on <os-a> and <os-b>, one on <os-c>, where both would clash.

Right:

    # Builds both variants on <os-a> and <os-b>, and one variant on <os-c>,
    # where both variants would clash.

### Introduce a term before any sentence leans on it

In every comment, doc-comment and Markdown doc (any `.md` file) you write, a
term, a naming pattern or a group of symbols is first introduced, and only
then used: the sentence that says what it is comes before every sentence that
relies on it, including a warning or a note further up the same comment. A
reader who meets "the methods without a suffix" or "the second form" before
learning which suffix or which forms has to guess, and has to read the comment
twice.

- Open with what the reader needs in order to follow the rest: the pattern
  itself, such as "each method comes in two forms, a plain one and a twin
  whose name ends in `<Suffix>`", then what each form does.
- Never define a group by what it lacks before the reader knows what the others
  have ("the methods without a `<suffix>`"); name both groups first.
- When an existing paragraph already refers to the term, move the introducing
  paragraph above it, rather than repeating the definition there.
- When you touch a comment that uses a term before introducing it, reorder it
  in the same change.

Wrong:

    // The calls without a prefix run at once. The `defer` calls wait for the
    // next idle tick.

Right:

    // Each call comes in two forms: a plain one, such as `run()`, and a twin
    // whose name starts with `defer`, such as `deferRun()`. The plain form
    // runs at once; the `defer` form waits for the next idle tick.

### In a comma-separated list, a comma only separates items

In every comment, doc-comment and Markdown doc (any `.md` file) you write, once
a sentence lists items with commas, each further comma reads as the next item.
A reason or clause that belongs to one item never joins with another comma
(`, where ...`, `, which ...`, `, since ...`): put it in parentheses right
after that item, `(since <reason>)`, or give it a sentence of its own.

Wrong:

    # Ships <x> on <os-a> and <os-b>, <y> only on <os-c>, where <reason>.

Right:

    # Ships <x> on <os-a> and <os-b>, and <y> only on <os-c> (since <reason>).

- When the list already sits inside parentheses, a second pair nests poorly:
  close the first pair, then give the reason its own sentence.
- When you touch a comment whose list carries such a comma clause, rewrite it
  in the same change.

### Never leave a stub comment line of 17 characters or fewer

A wrapped comment must not leave a runt line whose text is 17 characters
or fewer — an orphan like `// a PTR row.` (the words `a PTR row.` are 10
characters). Measure the words on the line, not the `//` marker or the
indentation. Such a stub wastes a whole line on a few words and reads as
broken.

Rebalance the wrap so every line carries real content: pull words up from
the line above, or restructure the sentence to span one line more or one
line fewer — whichever reads well — so no line falls to 17 characters or
under. Do this WITHOUT dropping any detail the comment carried; reword or
re-flow, never truncate.

When you touch a comment that ends in (or contains) such a stub line, fix
the wrap in the same change.

### Coined compound terms — hyphenate two words, quote three or more

When a comment invents a term for one idea by gluing words together, the
shape of that term follows fixed rules so the reader never trips over a
word split awkwardly across a line break:

- A coined **two-word** term — two words standing in for one idea, like
  `byte distance`, `scan window`, or `first pass` used as a single noun —
  joins with a hyphen: `byte-distance`, `scan-window`, `first-pass`.
- Never line-break inside such a hyphenated two-word term. If it does not
  fit on the current line, move the whole term down to the next line
  rather than splitting it across the break.
- A common everyday two-word phrase that is NOT a coined term — ordinary
  wording like `made up`, `set up`, or `roll back` — does NOT take the
  hyphen. It still inherits the no-line-break rule, though: keep its two
  words together on one line, never split across the break.
- A coined term of **three or more words** takes double quotes instead of
  hyphens: `"first string pointer"`, `"copy on write"`. The no-line-break
  rule does NOT apply to these quoted terms — they may wrap across lines
  like ordinary prose.

When you touch a comment that splits a two-word term across a line break,
or writes a coined two-word term without its hyphen, fix it in the same
change.

### Variable and field doc comments — strict

Some AI agents (Codex among them) break this rule again and again,
so it gets its own subsection and must be applied to every field,
member, and top-level variable doc comment with no exceptions.

A doc comment on a field, member, or top-level variable MUST explain
what the value is _good for_ in the surrounding logic — the role
it plays, the decision it drives, or the behavior it makes possible.
It MUST NOT describe the variable as a chunk of memory or as a
box that "stores", "holds", or "keeps" something.

**Banned opening words and phrases** for field, member, and
top-level variable doc comments — never write these, and rewrite
any you meet while editing nearby code:

- `Stores ...`, `Stores ... used by ...`, `Stores a reference to ...`
- `Holds ...`, `Holds the ...`, `Holds a reference to ...`
- `Keeps ...`, `Keeps a ...`, `Keeps track of ...`
- `Contains ...`, `Contains the ...`
- `Reference to ...`, `A reference to ...`
- `Tracks ...` when used in the "stores a reference to" sense
- Any like phrasing whose only meaning is "this variable
  contains X" — that is the type system's job, not the doc
  comment's.

**Bad** (do not write):

- `Stores the user id used by the dialog.`
- `Holds the current selection.`
- `Reference to the parent controller.`
- `Keeps the list of pending uploads.`

**Good** — describe the role the value plays:

- `Identifies the signed-in user for permission checks in the
  dialog.`
- `Marks which row is currently editable so blur saves the right
  one.`
- `Lets the dialog ask its parent to refresh after a successful
  save.`
- `Drains in FIFO order on retry; entries here block the next
  upload until they finish.`

When you find a banned-shape comment in code you are touching, you
MUST rewrite it into a role-describing form in the same change. Do
not just drop the banned word, do not leave the comment as is,
and do not skip the rewrite because the surrounding edit was small.

### Field documentation lives on the field — not at use sites

When a field, member, or top-level variable behaves in a non-obvious
way (filled in lazily, has a lifecycle, reset rules, who sets
it, who clears it, what it no-ops on), put that explanation on the
field's own doc comment at the declaration. Do not hide the same
explanation in `//` comments at the use sites — readers looking for
what the field is for must find it on the declaration, not by
grepping for assignments.

- The field declaration MUST carry a doc-comment block that describes
  the role the field plays, who sets the value, who uses it, and any
  reset / clobber / no-op behavior that matters to a future reader.
- Inline `//` comments at use sites MUST NOT re-explain the
  field's purpose. Use the inline comment only for the _local
  section's_ intent (per the section-comment rule above), never as
  a paragraph that recaps what the field is.
- When you touch a use site whose nearby `//` comment describes
  the FIELD (rather than the local section), lift that text up into
  the field's doc-comment and cut the inline comment back to whatever
  the local section actually does.
- A lazy or optional field — set later by one helper, used by
  another, and cleared when done — is exactly the case this rule is
  for: the contract belongs on the field, not spread across two
  `//` blocks.
- In a private header (`_p.h`) the field doc-comment stays SHORT: at
  most 2 lines on the declaration. A doc-comment that would run to
  MORE than 2 lines does not grow on the header — it moves to the
  matching `.cpp`, beside the code that gives the field its behaviour
  (the same placement the multi-line-header-comment rule below uses).
  This keeps a `_p.h` scannable as a layout, not a prose document. A
  member whose role is already plain from its name and its use sites
  can carry no comment at all — prefer removing an over-long header
  comment to relocating it when the source already explains the
  mechanism (e.g. a `TRACE/` block at the behaviour's real site).

### A general mode's docs name what it does, not the parts that use it

A general mode is a switch or a setting that many parts of the code read: a
log level, a dry-run flag, a shared debug option, and the like. Its docs say
what the mode means; they do not list the parts that read it or what each part
does under it. Hence the mode knows nothing of the parts that use it, and a part
that starts or ends using it leaves the mode's docs as they are.

- Document such a use on the part that uses the mode: that part's own doc
  comment says what it does differently under the mode.
- Before you document a use on the mode itself, ask the user, at least once
  in each session, whether the mode's docs should name such uses or remain
  unchanged. Until the user answers, leave the mode's docs unchanged.

## Threading

Rules for comments on code that more than one thread runs.

### Name the atomic that syncs memory-order, and say `memory-order`

A comment that explains which access orders which other memory names the
atomic by its real field name, and writes `memory-order`, never a bare
`order`:

- Name the field the threads share (`m_state`, `refCount`, `pending`), never a
  local copy of its value (`count`, `tmp`, `value`): the copy is one thread's
  snapshot, and orders nothing.
- Write `memory-order`; a bare `order` reads as the order of steps, of items,
  or of calls, which is a different thing.
- Say what the access does with a verb that names it: "`<field>` syncs
  memory-order" (or "releases" for the writer and "acquires" for the reader),
  not "the `<copy>` carries the order".

Wrong:

    // The value carries the order, hence the flag read below is seen.

Right:

    // `m_state` syncs memory-order: its release write publishes the flag,
    // and this acquire read sees it.

## Mappings

A mapping pairs a wording to avoid in comments and doc comments with the
wording to write in its place. When a comment you write or edit would use a
phrase from the `Avoid` column, write the matching `Use` phrase instead. The
table is the one home for these word-level preferences, so a new one is a new
row here, not a new section.

| Avoid | Use | Why |
|---|---|---|
| `as with` | `just like` | Reads as a plain comparison. |
| `<term>, that is <other term>,` (or `i.e.`) \
| `<term> and/or <other term>` (as in `lax and/or relaxed memory-order`) \
| Names both terms for the one idea, with no aside to hold. |
| `however <adjective>` meaning "no matter how" (`however small`) \
| `no matter how <adjective>` (`no matter how small`) \
| `however` reads as a contrast; write it only where "so far so good, but" \
  fits in its place. |

- Match the `Avoid` phrase as a phrase, in any letter-casing, and keep the
  rest of the sentence as it is; reword further only when the swap breaks the
  grammar.
- These are preferences for new or edited comments. Do not sweep a file's
  untouched comments to apply them.

## Doc-comments use doc-comment syntax, not a plain `//` block

The rule is a hard **scope** rule, so decide by WHERE the comment sits:

- **Outside any function/method body** -- at file, namespace, class, method, or
  field scope (a comment above a declaration, a member, a type, or a section of
  them) -- a comment may ONLY be a **doc-comment** (`///` triple-slash, or a
  `/** ... */` / `/*! ... */` block) or a protected **`TRACE/` block** (the
  project's tracement records; see [`comment-trace.md`](./comment-trace.md)). A
  plain `//` line-comment block is NOT allowed there. In particular, a multi-line
  `//` block sitting above a class member or declaration is always wrong -- make
  it a doc-comment.
- **Inside a function/method body** -- the logic and section notes on the
  statements within it -- a plain `//` comment is the norm (per the
  section-comment rules above). Do not promote those to doc-comments.

So the comment that documents a symbol -- what a method, function, class, field,
or file is FOR, sitting at the top of that symbol's declaration or definition --
must be written as a doc-comment, never as a plain `//` line-comment block. A
`//` block reads as an inline aside, not as the symbol's documentation, and
doc-aware tools (IDEs, doc generators) will not treat it as the symbol's docs.
The moment a comment's job is to say what the symbol below it is for, give it
doc-comment syntax.

- Match the marker the stack and the surrounding file already use for docs. XD's
  test code uses `///` (see `platforms/qt.md`); other stacks may use
  `/** ... */`. Pick that one and stay consistent.
- This governs the top-of-symbol documentation only. A `//` note that explains
  one statement or one section inside a method body stays a `//` note -- do not
  promote those to doc-comments.
- A comment's ROLE, not where it currently sits, decides whether it is a
  doc-comment. A substantial explanation of what a method is FOR -- its purpose,
  what it returns, the contract behind that return -- is a doc-comment even when
  it is parked as the first `//` lines INSIDE the method body. Lift it out to
  ABOVE the method and give it doc-comment syntax; do not leave a
  method-describing paragraph sitting inside the body where it masquerades as a
  local section note. The size and scope give it away: one step of the body
  earns an inline `//`, but a paragraph describing the whole method is its
  doc-comment and belongs above it.

### C/C++ multi-line doc-comments live in the source file, not the header

In C or C++, a doc-comment longer than a single line — the kind that
describes a declaration, e.g. `Like deleteChildren(), but only the children
the filter selects ...` — belongs in the `.cpp`/`.c` file, never in a
header. Two placement cases:

- Usual case (header declares, source defines): put the doc-comment right
  before the matching definition in the `.cpp`/`.c`; leave only the bare
  declaration in the header, with no multi-line comment on it.
- Header-defined logic (the thing is fully defined in the header — an
  inline function or method — so it has no separate source definition):
  still do not leave the multi-line comment in the header. Walk upward from
  the documented thing through its enclosing declarations — its closest
  ancestor declared in the header, then that ancestor's ancestor, and so on
  — until you reach one that DOES have a definition in the source, and put
  the doc-comment right after that ancestor's definition.

The relocated comment must be a real doc-comment and obey every doc-comment
rule above (action-word opener, sits above the line, ends with a period),
not a loose `//` block. Whether even a short single-line comment may stay in
the header is decided by the file-level rule below.

### A header carries no comment on a declaration when a source file defines the symbol

Read at the FILE level, the rule above becomes absolute for a comment that
DOCUMENTS a declaration: a `.h`/`.hpp` header carries NO such comment -- not
a `//` line, not a `/* */` block, not even a `/**` doc-comment -- on any
symbol that a matching `.cpp`/`.c` defines. The documentation belongs on the
definition in the source file; the placement cases in the rule above say
exactly where it lands there. The header keeps only the bare declaration.

Finding the "matching source file": strip any private-header `_p` suffix from
the header stem when looking for it -- `qfoo_p.h` (and `qfoo.hpp`, `qfoo_p.hpp`)
all match `qfoo.cpp`; the source is NOT named with a `_p`. When the symbol is
defined in a platform-suffixed source (`qfoo_unix.cpp`, `qfoo_win.cpp`, ...),
the doc-comment still belongs in the UN-suffixed `qfoo.cpp` when one exists --
put it beside a platform source only when the symbol exists on that one platform
alone. So a header method/member carries no out-of-body doc-comment whenever
ANY such matching `.cpp` defines it; only a genuinely header-only symbol (no
matching source at all) keeps its doc-comment in the header, per the exceptions.

The exceptions:

- A header with NO matching source file -- a header-only unit such as an
  inline function, a template, or a struct defined entirely inline. There
  the documentation has nowhere else to go, so it may stay, but ONLY as a
  `/**` (or `/*! */` / `///`) doc-comment on the symbol, never as a plain
  `//` or `/* */` block.
- A single-line `//` comment that sits INSIDE the body of a method or
  function -- the same in-body logic and section notes the body rules above
  allow -- stays wherever the body lives, header or source alike.
- A `// MARK:`-style navigation marker.

A `//` block sitting ABOVE a header declaration to document it is wrong
twice: a comment living in a header, and a symbol doc written in non-doc
syntax.

### In a doc-comment, leave a name the doc generator links bare

A doc-comment names a symbol of its own project without backticks; hence the
language's default document generator (Doxygen for C and C++) turns the name
into a link: write Widget::run() there, not `Widget::run()`, which the generator
shows as plain code with no link.

- Wrap a name in backticks inside a doc-comment only when it is a complicated
  signature the generator cannot parse (a template argument list, a
  function-pointer type, and the like), or when it belongs to another library,
  whose symbols the generator cannot link anyway.
- A plain `//` comment keeps the backtick rule ("Wrap a code name in
  backticks"), since no generator reads it.
- The forms that make Doxygen link a macro, a member, or an overloaded function
  live in `lang/doxygen.md`.

## Repeated comments, multi-site fixes, and call-stack traces — see `comment-trace.md`

Whenever the same comment needs repeating, or ONE issue or fix touches
more than one place in the code (each spot wanting a comment that ties it
back to the same root cause), or a comment needs to trace a call-stack, or
what each call of the call-stack does, then the AI-agent should learn
styling from the [`comment-trace.md`](./comment-trace.md) file and use that
as the comment rules in said cases.

Do not miss the multi-place case: the moment a single change lands in
several spots — a fix whose edits span two or more locations, a type or
feature altered across files, an issue whose sites each need marking — that
is a `comment-trace.md` case, and its `TRACE/` numbered scheme (`#1`
carrying the full detail at the root cause, `#2`+ tying the related sites
back to it) is required. Do not instead leave the related edits uncommented
or explain each one in isolation as if unrelated.

### `TRACE/`-prefixed comment blocks are protected

`TRACE/`-prefixed comment blocks are forbidden from being edited, unless the
AI-agent itself added them, or if they are no longer correct and are the
opposite of truth. Such a block records the project's tracement (its writing
style lives in `comment-trace.md`), so leaving it untouched keeps that record
trustworthy: do not reword, reformat, renumber, or "modernize" it. Only when a
nearby code change makes the block state the opposite of the truth do you
correct it, and then only as much as it takes to clear the conflict.

### Reason/trace workflows that are not a full `TRACE/`: bullet the steps

Not every cause-and-effect trace rises to a full `TRACE/` block. When a plain
comment still has to explain a *workflow* (a chain of steps, a call-stack path,
or the sequence of events by which a bug arises or that a fix prevents), do not
run those steps into one prose sentence stitched together with `->`, "then",
"which", and "so". Lay them out as `*` bullet points, one step per bullet, in
order: a reader chasing a failure path scans ordered bullets far faster than a
paragraph, and each step stays independently editable when the surrounding code
changes. Use `*` as the bullet character.

For example, rather than a run-on:

    // Destroying dtp's listener closes its data socket, whose disconnected()
    // runs socketConnectionClosed() -> connectState(CsClosed) ->
    // dtpConnectState() -> readyRead(), which would then read the freed
    // commandSocket.

write the workflow as bullets:

    // When dtp is torn down:
    // * destroying its active-mode listener closes the data socket;
    // * the socket's disconnected() runs QFtpDTP::socketConnectionClosed();
    // * that chains connectState(CsClosed) -> dtpConnectState() -> readyRead();
    // * readyRead() then reads the already-freed commandSocket.

This is the lightweight case. The moment the trace spans multiple code sites, or
needs numbering to tie them together, it is a full `TRACE/` case (above) instead.

Outside such a step workflow, the most important reason for why the code does
what it does goes at the TOP of the comment, never at its bottom. This holds for
a comment that shows code, too:

- A comment that shows ONE alternative the code does not take wraps it in a
  single markdown code block: the reason comes first and its line ends with
  `else would do:`, the code block follows, and the comment closes with
  `instead of:` right above the code it explains. Nothing goes below the
  block but that closing line, so the reason is never pushed under the code.

      // Emits by index with the argument the receivers read, since a plain
      // emit passes none, hence reading one is undefined-behavior, else
      // would do:
      // ```
      // widget.changed();
      // ```
      // instead of:
      QMetaObject::activate(&widget, index, argv);

- A comment that shows several code blocks (alternatives compared, or the
  steps of a workflow) is not bound by that wrapping, but still opens with its
  most important reason.
- Code inside the block keeps its own formatting (see "Wrap a code name in
  backticks"), and is indented with the comment's text.
