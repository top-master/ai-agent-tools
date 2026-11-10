# Language: C++

Rules for writing and editing C++, layered on top of the active platform rules.
On a Qt and/or XD platform, `platforms/qt.md` redirects here, so these rules
apply to that work as well.

## Qt and/or XD

### Encode new flags with two set bits

For a new `QFlags` type or other bit flags, give each independent flag the
binary pattern `101`, shifted three positions for each successive flag. Thus
`000000` has no flags and `101101` has both of the first two flags. A partial
pattern such as `010000` indicates invalid data. A bit-membership check alone
does not detect every invalid pattern; validate the full value when detection
is needed.

Apply this encoding to new flags. Change an existing flag type's values only
when the user explicitly asks for those values to follow these flag rules.

## Lambdas: forbidden in the Qt/XD source-tree, limited elsewhere

A lambda used as a signal's slot, or a lambda defined inside another lambda,
does not compile on MSVC 2010: it rejects a lambda nested in another lambda
because the inner one cannot capture the outer's `this` and/or variables
("a lambda capture variable must be from an enclosing function scope"). The
shared code has to keep building on MSVC 2010, so:

- Inside the Qt and/or XD repository's OWN source-tree (the framework sources
  and their bundled tests and helpers -- anything that ships as part of Qt/XD
  and must build on every supported compiler): do NOT use a lambda at all,
  unless the prompt history explicitly asks for one. Replace a slot lambda with
  a named member function wired through the pointer-to-member `connect()`
  overload (it needs neither moc nor a lambda), recovering per-call state from
  `sender()` and/or a value stashed with `setProperty()`; replace a local
  helper lambda with a named member and/or static function.
- Inside a project that merely USES Qt and/or XD (an application and/or library
  built against them, not part of their source-tree): a lambda is allowed, but
  only to a limited degree. The moment a lambda would need to contain another
  lambda, the OUTER one is forbidden from being a lambda and must become a
  named function instead; a lambda may never enclose another lambda.

The reason is MSVC 2010's inability to handle lambda-in-lambda chains. Keeping
the enclosing scope a real function scope (not a lambda) is what lets any inner
callable capture correctly, so the source-tree bans lambdas outright and every
consumer at least bans the nested case.

## Doc-comment style: `/*!` (or `///`), never a `//` block

C++'s doc-comment style is the QDoc/Doxygen banner block **`/*! ... */`** (Qt's
own convention) or **`/** ... */`**, and for a one-liner the triple-slash `///`.
That is what documents a class, method, function, field, or file -- and per
`comment.md`'s scope rule, anything at class/namespace/file scope (a comment above
a member or declaration) MUST use one of these, never a plain `//` line-comment
block. A multi-line `//` block above a member is always wrong: convert it to a
`/*!` block. Reserve plain `//` for notes INSIDE a function/method body.

- Match the marker the file already uses: Qt/XD framework headers and sources
  document public API with `/*!` (QDoc) -- follow that. A `//` block on a member,
  even a private one, is not documentation; make it a `/*!` doc-comment.
- A multi-line doc-comment belongs in the `.cpp`, not the header (see
  `comment.md`); only when the symbol is header-defined with no source home does
  the `/*!` block stay in the header.
- A doc-comment names a member by its class, such as `IniWatcher::load()`, which
  Doxygen links; never through an access chain such as `watcher()->load()`, which
  it cannot link and which then reads as neither a link nor code. Write a chain
  only when the comment shows an expression as an example, and then in backticks
  (`` `watcher()->load()` ``).

## Write each doc-comment command in its `@` form

A doc-comment you write spells each Doxygen command with `@`, never with a
backslash: `@p <name>` for a parameter the text names, and `@param`,
`@return`, `@ref`, `@class`, `@internal` and the rest the same way, not
`\a <name>`, `\ref` or `\class`. A viewer that reads a backslash as an
escape shows `\a` as a control character, while the `@` form reads the same
in every viewer.

- A doc-comment you edit takes the form that the other doc-comments of its file
  use: in a file whose doc-comments write `\a <name>`, the edited one writes
  `\a` too; hence one file never mixes the two forms.
- A doc-comment you add to such a file still takes the `@` form.

## Format each commit with `~/projects/xd/bin/format --git HEAD~`

Right after each commit you make or amend in C++ code, run the format tool on
the lines that commit changed, from inside the repository:

    ~/projects/xd/bin/format --headless --git HEAD~

Then fold what it changed into that same commit (`git commit-amend`), and fix
the lines it reports for a person to fix, in that commit too, when they are
yours.

- `--git HEAD~` is the short form of `--git HEAD~...HEAD`: the tool adds
  `...HEAD` to a single revision that names no range.
- The tool exits with `1` when it changed a file or left an issue to fix,
  which is no failure; `2` is an error.
- A history rewrite that makes or changes commits (a fold, a rebase) runs the
  tool at each commit it rewrites, before the next one replays.
- Skip the run only while a prompt of the session explicitly asks not to
  format, and no later prompt took that back.

## Always brace the body of every loop and `if`/`else`

Every `for`, `while`, `do`, `if`, `else if`, and `else` gets a braced body -- even
when that body is a single statement. Never write the brace-less one-liner form.

    for (int i = 0; i < n; ++i) {
        doThing(i);
    }
    if (found) {
        result = value;
    }

    // NOT this:
    for (int i = 0; i < n; ++i) doThing(i);
    if (found) result = value;

Braces prevent the whole class of confusion the brace-less form invites: a second
statement meant for the body silently falling outside it (the `goto fail;` bug), a
macro that expands to more than one statement, and an edit or merge that lands a
new line just in or just out of the body by accident. The optimizer folds the
braces away, so this costs nothing at runtime and removes a real footgun.

This governs the code you write or edit. The one exception is verbatim
preservation: when `clean-room.md` says to keep a short method exactly as-is, do
not reformat it; otherwise every body you author or touch gets its braces.

## A multi-line condition closes with `) {` on a line of its own

A C++ condition (of an `if`, `while`, or `for`) that does not fit one line
breaks operator-first, 4 spaces per nesting level, as the shared rule "Break a
long condition operator-first" says, with one exception: the condition's outer
`)` always closes on a line of its own, at the column of the `if`, and the
body's `{` follows it on that same line.

    if (cache.excludes(ReadyFlag)
        && ! Loader::load()
    ) {
        return result;
    }

- The `)` on its own line already sets the body apart from the condition's last
  operand line; hence a `{` on a further line of its own adds nothing, and is
  left out.
- A nested group inside the condition keeps the shared rule's two closing
  forms.
- This governs the conditions you add or edit; pristine upstream code keeps its
  layout.

## Wrapping a parameter list

These rules lay out the parameter list of a function, method, or constructor
whose declaration or definition runs past 75 columns, so that parameters that
belong together (a receiver and its member, a buffer and its size, a name and
its id) read as one unit. They govern the declarations and definitions you add
or edit.

- Wrap the list after a comma, each continuation line starting under the first
  parameter, and keep related parameters on one line, which may then run to 80
  columns. A pair that would pass 80 even so splits like any other parameters.
  Break only between parameters, never inside one.

      Widget(const QString &name, int id,
             const QObject *receiver, const char *member);
      bool Store::insertRecord(const QByteArray &key, qint64 version,
                               const char *data, int size);

- When the leading part (the return type and the qualified name up to the
  opening parenthesis) is so long that a related pair no longer fits under the
  first parameter within 80 columns, break right after the opening parenthesis
  instead: every parameter line is indented two steps (8 spaces) past the start
  of the declaration, and the related pairs still share a line.

      DocumentRepository::DocumentRepository(
              const QString &name, int id,
              const QObject *receiver, const char *member)

## Constructor initializer lists: break past ~70 columns

A member-initializer list that fits keeps to the constructor line:
`Foo() : a(0), b(0) {}`. Once the line would run past ~70 columns, break the list
onto lines of its own, each led by its comma (the first by the colon), aligned
under the colon one step past the constructor; the body's `{` and `}` then each
sit on a line of their own:

    MyClass()
        : myField1(0)
        , myField2(0)
    {
    }

- The colon and every comma LEAD their line; never leave a comma trailing at the
  end of the line before.
- Initializers that belong together (the fields of one feature, a pointer and
  its count, a set of flags) share one line, up to 80 columns, the same way the
  parameter list keeps related parameters together; an unrelated one starts a
  line of its own. A group that would pass 80 even so splits like any other.

      Connection(QObject *parent)
          : QObject(parent), socket(Q_NULLPTR), buffer(Q_NULLPTR)
          , retries(0), retryDelay(0), retryLimit(3)
          , name(QLL("default"))
      {
      }

So `MyClass() : m_rateLimit(0), m_responseDelayMs(0), m_fixedSessionTicketKey(false) {}`
(over 70 columns) becomes the form above. This keeps a long list readable, and a
changed group stays a one-line diff.

## Order matters for const: declare the const overload FIRST

When a function or method is overloaded on constness -- one version taking a
`const` argument (or a `const` member function) and returning a `const` result,
and a second non-`const` version returning a mutable result -- **declare the
`const` overload BEFORE the non-`const` one.**

    static const Foo *get(const Bar &b) { return b.d.data(); }   // const FIRST
    static Foo       *get(Bar &b)       { return b.d.data(); }   // then non-const

The reason is a real overload-resolution bug carried by some compilers (older
toolchains, several MSVC versions among them -- the same class of compiler whose
other quirks this file documents): when the overloaded name is called from a
`const` context -- a `const` member function calling it, or a call on a `const`
object -- and the `const` overload appears AFTER the non-`const` one, the buggy
compiler binds the call to the NON-`const` overload and then errors that a
non-`const` function is being invoked from a `const` context. Listing the `const`
overload first makes the compiler try (and select) it first, so the `const`
context resolves correctly. Because it is a compiler defect, the ordering is
load-bearing on the affected toolchains and must be preserved even where a
standards-correct compiler would not care.

This is general C++ -- it applies to any const/non-const overload pair (custom
accessors, `data()`, `begin()`/`end()`, `operator[]`, and the like), not just one
library's idiom. Whenever you author or reorder such a pair, keep `const` first.

## Store a returned pointer before dereferencing it

When a call returns a pointer you mean to write or read through, assign it to a
named local FIRST, then dereference that local -- never dereference the call
result in place.

    char *writePtr = buf.reserveFront(1);   // store first
    *writePtr = c;                          // then use

    // NOT this:
    *buf.reserveFront(1) = c;               // dereferencing the call inline

The inline form buys nothing: in a release build the optimizer folds the named
local away and emits the exact same assembly. What it costs is real:

- some compilers (the older / MSVC-class toolchains this file targets) mis-handle
  `*call() = value` -- rejecting or miscompiling it;
- when it does run and crashes or writes a bad value, it is far harder to debug
  with no named pointer to print, breakpoint, or step on;
- the named local is the obvious place to null-check (`if (writePtr) ...`) when
  the call can return null.

So: one call, one named pointer, then dereference the name. This applies to any
pointer-returning call (`reserve`, `data()`, `malloc`, a factory, ...), not just
one API. Shorter is not better when it is buggier and harder to debug for no
runtime gain.

## Relative includes name the current directory with `./`

When you `#include` a sibling header by a quoted, directory-relative path -- one
you want resolved next to the including file rather than through the `-I` search
paths -- write it with an explicit leading `./`:

    #include "./qlocale_p.h"    // pinned to this file's own directory

not the bare form:

    #include "qlocale_p.h"      // some toolchains try the -I dirs first

The bare quoted form is not reliable: several toolchains consult their `-I`
include directories ahead of the including file's own directory, so a header of
the same name elsewhere on the search path can shadow the sibling you meant. The
leading `./` pins the lookup to the current directory and removes that ambiguity.
Use it for every same-directory relative include; keep angle brackets
(`<QtCore/...>`) for the headers you genuinely want found through the search
paths.

## Name a new file with `-` between its words, one content per file

A file you add names its words joined by a `-`, never glued together and
never joined by a `_`: `config-scanner.h` and `config-scanner.cpp`, not
`configscanner.h` or `config_scanner.h`. A reader sees the words of the name at
a glance, and the name of a class like `Config::Scanner` maps to its file
without guessing.

- Each content gets its own header and source pair, named for it: one class
  (`Config::Scanner` in `config-scanner.h`, `Config::Parser` in
  `config-parser.h`), with only what serves that class alone beside it (a
  typedef of it, a small helper type no other file uses). Two classes that each
  stand on their own never share one file.
- A class without logic of its own (a data class whose members are all inline)
  gets a header alone, with no source file.
- Every class gets its own pair, even one that only a registry creates (each
  rule of a tool, say); many such classes sit in a folder of their own
  (`rules/reference-space.h`), whose name then stands in for a prefix or
  suffix the file names would repeat (no `-rule` on each).
- A helper function that one class alone uses stays a `static` of that class's
  source; helpers that several classes share form one pair named for their
  group (`rules/comment-helpers.h`).
- A name that a tool sets keeps its own form: a QtTest test source
  (`tst_<name>.cpp`), a qmake feature named after its `CONFIG` value, and a
  file a generator writes (`moc_<name>.cpp`).
- This governs the files you add. A file that already exists keeps its name,
  unless the user explicitly asks for these naming rules to apply to existing
  files as well. The platform rules may limit it further (see the platform
  file).

## Spell out `inline` on new inline code

A function or method you add with its body at its declaration (inside a class
or struct body, or in a header) carries the `inline` keyword, unless a
force-inline macro such as Qt's `Q_ALWAYS_INLINE` already marks it. The
standard makes a member defined in its class body inline without the keyword,
yet some supported compilers mishandle such a definition when the keyword is
missing; writing it out costs nothing.

    inline bool isEmpty() const { return size() == 0; }

- Exception: in a class or struct whose other in-body methods all leave
  `inline` out, a new method leaves it out too, to match them.
- An inline method that overrides keeps its `inline`, too. MSVC 2010
  rejects `override` (and Qt's `Q_DECL_OVERRIDE`) next to `inline` (error
  C2216), a limit of that compiler rather than of the C++11 standard;
  hence, where XD provides it, mark such a method `Q_DECL_OVERRIDE_IL`,
  which is `Q_DECL_OVERRIDE` for an inline method and expands to nothing on
  that compiler.
- This governs code you add; do not sweep existing definitions for it.

## Inline only a short body: 5 lines, calling at most 5 out-of-line functions

A function you make inline (with `inline`, a force-inline macro such as
`Q_ALWAYS_INLINE`, or a body in its class) has at most 5 lines between its
braces, and those lines call at most 5 out-of-line functions; anything longer is
defined in its source file. Each call site gets its own copy of an inline body;
hence a longer one only grows the code that calls it.

- Count the lines of the body itself, not its braces, nor a blank or comment
  line in it.
- An out-of-line function is one that is not inline itself: a function a source
  file defines, a virtual call, or a destructor of that kind. An inline helper
  the body calls counts with the out-of-line calls of its own body.
- A body that would pass either limit stays out-of-line, even when every other
  method of its class is inline.
- An inline definition in a header that sits outside its class body goes
  between `#ifndef Q_MOC_RUN` and `#endif // Q_MOC_RUN`, which moc predefines
  (never `QT_MOC_RUN`, which nothing defines); hence moc, which only needs the
  declarations, skips the bodies.

## Outline member definitions reach their own members through `this->`

When a member function's body lives OUTSIDE the class body -- an out-of-line
("outline") definition such as `QDebug &QDebug::operator<<(...)` written below
the class, or in a different header than the one that declares the class -- call
every other member of the same class through an explicit `this->`, never a bare
name:

    Q_ALWAYS_INLINE QDebug &QDebug::operator<<(const QStringNoQuote &t)
    {
        if (this->autoInsertQuotes()) {   // this->, not a bare autoInsertQuotes()
            this->noquote();
            *this << static_cast<const QString &>(t);
            this->quote();
            return *this;
        }
        *this << static_cast<const QString &>(t);
        return *this;
    }

Away from the class body -- most of all when the body sits in a separate header --
the explicit `this->` marks each call as a member of THIS class, so a reader need
not hunt down the class body to tell a member call from a free function. It is
also the very discipline a template member REQUIRES (a member reached through a
dependent base is only found via `this->`), so writing it on every outline body
keeps one uniform habit that never trips that rule. Inside the class body itself
the members are already in scope, so the bare name stays there.

## Reach a base class's members through `this->` or `super::`

These rules make every use of a base class's members visible as one, in the
classes and code you add: a reader tells a base member from a free function, a
global, or the class's own member at a glance.

- Give each new class that has a base a private `typedef <Base> super;`, the
  first declaration of its body: before any `friend` declaration, the order
  most of the existing classes keep. A class with several bases names its main
  one. The platform rules may place it after a macro that must open the class
  (see the platform file).
- Keep an existing `super` typedef even when it is unused; do not remove it
  as an unused declaration.
- The two prefix rules below (`this->` and `super::`) apply to code in a
  header, and to every member of a class whose base is a template (such as a
  `QHash<...>`), wherever that member is defined. Elsewhere a base member keeps
  its bare name, and only a call to a base version the class hides names it as
  `super::<member>`.
- Reach a non-static member of the base through `this->`
  (`this->find(key)`, `this->m_flags`). When the class hides that member with
  one of its own name, name the base one as `super::<member>`, never with
  `this->` in front: `super::` already says where the member comes from.
- Reach a static member of the base through `super::` (`super::connect(...)`),
  and so a type the base declares as well (a nested class, a typedef such as
  `super::iterator`), which is never reached through `this->`; in a template,
  write `typename super::<type>` where the type depends on a template argument.
- Code that names the base class outright for its own sake (a cast, a base
  constructor in an initializer list) keeps the class name.

## A named reference declaration keeps a space before the name (`Type & name`)

When a reference declaration BINDS A NAME -- a parameter or variable -- put a
space on each side of the `&`, between the type and the `&` and between the `&`
and the identifier:

    QDebug &operator<<(const QStringNoQuote & t);   // const QStringNoQuote & t
    const QString & s = ref();                       // not  const QString &s

not the sigil jammed against the name (`const QStringNoQuote &t`). This matches
the surrounding Qt/XD declarations -- `operator<<(const QString & t)`,
`operator<<(const QByteArray & t)` -- and the spaced form is the one some
older/stricter toolchains parse most reliably when a `&` would otherwise butt
straight up against the identifier.

This governs a `&` that is followed by a NAME. A reference with no identifier
after it is unaffected: a type-only cast (`static_cast<const QString & >(x)`) and
a reference RETURN type fused to the function name (`QDebug &operator<<`, `QString
&data()`) keep their existing spelling. Pointers keep the codebase's own
`Type *name` convention (see the store-a-returned-pointer rule) -- this rule is
about `&`, not `*`.

## Put a space before every `>` that closes a template or cast

Some supported toolchains only accept a template-argument list or a cast's angle
brackets when a space precedes each closing `>`. Two adjacent `>` are the classic
trap -- `QList<QSharedPointer<Foo> >`, never `<Foo>>`, which older compilers
tokenize as `operator>>` -- but write the space before EVERY closing `>`,
single-level ones included, so the spelling is uniform and never depends on how a
compiler splits the token:

    reinterpret_cast<QObjectPrivateScoped * >(p)   // not <QObjectPrivateScoped *>
    QList<QAbstractEventDispatcher::TimerInfo >     // not <... TimerInfo>
    QPointer<QObject >                              // not <QObject>
    QList<QSharedPointer<Foo > >                     // nested: a space before each

- This covers `<...>` that names TYPES: a template instantiation and the type
  argument of a `*_cast<...>`. It does NOT touch `operator>`, `>=`, `->`, a
  right-shift `>>`, or a greater-than comparison -- those are not template or cast
  brackets.
- It composes with the `Type & name` reference rule: a cast whose type ends in a
  reference gets both spaces -- `static_cast<const QString & >(x)`.
- Leave pristine upstream code as it is; apply this to the lines the fork adds or
  edits, the same as the other spelling rules here.

## Threading

Rules for C++ that more than one thread runs.

### Atomics

Rules for atomic variables (`std::atomic`, Qt's `QAtomicInteger` and
`QAtomicPointer`, and classes built on them) and the memory order of each
access.

#### Acquire and release order other data; a relaxed atomic orders nothing

A memory order says which other reads and writes of the same thread may move
across an atomic access, by the compiler or by the CPU:

- A release write (`memory_order_release`, Qt's `storeRelease()`) keeps every
  read and write above it above it: it is the last thing the thread did. What
  comes after it may still move up.
- An acquire read (`memory_order_acquire`, Qt's `loadAcquire()`) keeps every
  read and write below it below it: it is the first thing the thread does
  next. What came before it may still move down.
- An ordered read-modify-write (`memory_order_acq_rel`, Qt's
  `testAndSetOrdered()` and `fetchAndAddOrdered()`) keeps both directions. A
  load cannot release, since a read has nothing of its own to publish; hence
  there is no ordered load to reach for.


The two halves work only as a pair. Thread A writes its data and then sets a
flag with release; thread B tests the flag with acquire and sees it set; from
then on, B sees everything A wrote before the flag (A's release
synchronizes-with B's acquire). An acquire read of a value that the writer set
with relaxed order promises nothing about the writer's other data, and a
release write that every reader tests with relaxed order publishes nothing.

Testing a relaxed flag in an `if` is not a substitute for acquire:

- Writes are safe: a CPU never makes a write it ran ahead of a branch visible
  to other threads, and throws the work away when the guess was wrong (a
  control dependency).
- Reads are not: the CPU (an ARM core in particular) may run the reads after
  the `if` before the flag's load completes, guessing that the branch is
  taken. When the flag turns out set, the guess was right, nothing is thrown
  away, and those reads keep the values they got before the flag arrived,
  which may be the data's old values. The compiler may also lift such a read
  above the test, for instance to keep a value in a register.

Hence a stale read takes all three of these conditions: another thread wrote
some data, that thread then set the atomic, and this thread reads that data
after it tested the atomic. A flag that only its own thread uses, or one whose
test is the whole answer (a setting that is on or off, with nothing read
afterwards that another thread wrote along with it), has nothing to read stale.

"After the test" means everything this thread runs from then on, not only the
lines right below the access. The atomic's value, or a decision taken on it,
travels with the call stack:

- a function that returns the result (a getter such as `isReady()`, or a
  `bool` that says whether this call won a race) hands it to its caller, and
  the caller's code after the call counts as after the test;
- so does every caller further up that acts on it, and every function those
  callers go on to call;
- hence a function whose callers are not all known (a public or exported one)
  cannot show that nothing after its test reads data of other threads, and
  counts as reading it.

A relaxed atomic is still not a plain variable. It orders nothing around it,
yet:

- a read never sees half of one write and half of another;
- two threads using it at once is defined behavior, while for a plain variable
  it is undefined, and the compiler may assume it never happens;
- every access is a real one: a loop that tests it re-reads it each time, while
  a plain variable may be kept in a register forever;
- a read-modify-write (a compare-and-swap, a fetch-and-or) is indivisible: two
  threads that set different bits at once keep both, while a plain `x |= bit`
  can lose one;
- all threads agree on one order of the changes to that variable, and none sees
  it go back to an older value after a newer one.

Sequential consistency (`memory_order_seq_cst`) adds one thing acquire and
release lack: it keeps a write from moving after a later read of a different
variable. Only the pattern of two threads each writing one atomic and then
reading the other one needs it. Changes to a single atomic variable already
fall into one order every thread agrees on.

A class or library that hands out an atomic cannot know what other threads
write along with it, nor what its callers read after testing it. Seen from
inside the class, each of the three stale-read conditions above has to be
taken as true:

1. Another thread wrote some data: the class cannot rule that out, since it
   does not see the other threads.
2. That thread then set the atomic: a caller that tests the atomic is asking
   about a change it did not make itself, else it would already know the
   answer.
3. This thread reads that data after the test: the caller's code after the
   test may read anything, the other thread's data included.

Where the design itself rules that out, because no other thread can touch
anything this thread reads after the test, along the whole call stack (the
data belongs to this thread alone, or only this thread ever uses the atomic),
relaxed order is enough there, and that call site may use the relaxed
accessors, such as XD's `QAtomicFlags::includesLax()` and `excludesLax()`.

Hence:

- Make its default accessors ordered: acquire reads, and release or ordered
  writes, as a pair.
- Offer the relaxed accesses as a separate, named opt-in, never as the default.
- Use the relaxed form only at a call site that knows the atomic guards no
  other data: only its own thread uses it, or nothing this thread reads after
  the test, in that function or in any caller it returns the result to, was
  written by another thread along with it.
- Never mix halves to publish data: an acquire read with a relaxed write (or
  the reverse) looks safe, and is not.

The smallest correct pair, with `std::atomic<bool> ready`:

    // Thread A publishes `result`.
    result = compute();
    ready.store(true, std::memory_order_release);

    // Thread B reads it only after it saw `ready`.
    if (ready.load(std::memory_order_acquire)) {
        use(result);
    }

#### An access that something else already orders may be relaxed

When another mechanism already makes the reading access run after the write,
the atomic's own order adds nothing, no matter how short the gap between the
two accesses (even a nanosecond). Relaxed order is then enough. Examples of
such a mechanism:

- a timer the writer armed, whose event holds the read: Qt starts a timer, and
  delivers its events, only in its object's own thread; hence the write and
  the read run in one thread, in that order;
- an event or a queued call the writer posted, whose handler holds the read:
  the event queue's mutex orders the hand-off;
- a thread the writer starts after the write, which then reads it: starting a
  thread orders everything before the start.

The exception is an atomic that guards other data that other threads change
outside that mechanism: such data keeps ordered access, by the rules above.

#### A class meant for threading keeps ordered atomics

A class whose job is threading (a thread class, a worker or task base, a
scheduler, anything that hands work or objects between threads) keeps ordered
access on its atomics, even where its own code would get by with relaxed
order. Such a class is a base for subclasses, which:

- override its virtual methods, and run their own code in the steps that the
  base's atomics order (before a flag is set, or after it is tested);
- read and write their own members there, which the base cannot see;
- rely on the base being thread-safe, as its purpose promises.

Hence the base cannot show that nothing after its tests reads data of other
threads: that code belongs to subclasses not yet written. Relaxed order stays
for classes that are not about threading, where the rules above allow it.

## Forward declaration

A forward declaration lets a header name a type or a function without
including the header that defines it. The rules below keep such a header
building and linking in every translation unit, whether or not that unit also
includes the full definition.

### Never forward-declare an inline function that another header defines

An inline function must be defined in every translation unit that uses it. A
header that only declares `inline void destroyWidget(Widget *);`, while another
header defines it, breaks that rule in each unit that sees the declaration
alone:

- The compiler warns that the function is used but never defined (GCC: "used
  but never defined", Clang: `-Wundefined-inline`) and emits a call to an
  outside symbol.
- With optimization on, the unit that does see the definition inlines it and
  keeps no standalone copy; hence the link fails with an undefined reference.
  Without optimization it may link, by luck only.

Declare such a function in the header as an ordinary (exported, where the
library needs it) function instead, and define it once in a source file, where
every type it needs is complete.

### A template instantiated in a header emits its calls in every unit

An explicit instantiation in a header (`template struct Holder<Widget>;`, or a
macro that expands to one inside the library) builds the template's members in
every translation unit that includes the header. Each function those members
call must then be callable there: defined in that unit, or an ordinary function
that some source file defines.

- Writing `extern template` in the header everywhere, with the one explicit
  instantiation in a single source file, links; but each unit that sees only a
  declaration of an inline function the members call still warns that it is
  never defined. It does not make the inline forward declaration above safe.
- MSVC 2010 accepts `extern template` only as a nonstandard extension (warning
  C4231), and it may build the inline members of a `dllimport` class to inline
  them; hence code built with it relies on neither.

### Delete a forward-declared type through a source-file function

A `delete` on a type the unit only forward-declares compiles with a warning
(`-Wdelete-incomplete`), and is undefined behavior when the type's destructor
does any work. When a header must delete a type it only declares, it calls an
ordinary function declared there and defined in a source file that includes the
type's full definition. The header holds the declaration:

    void destroyEngine(Engine *engine);

and the source file the definition:

    void destroyEngine(Engine *engine)
    {
        delete engine;
    }

- Route only that forward-declared type this way, for example through a full
  specialization of the deleter template for it. A generic deleter keeps a plain
  `delete ptr;`: whoever builds the owning object from a `new` already has the
  complete type.
