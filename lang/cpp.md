# Language: C++

Rules for writing and editing C++, layered on top of the active platform rules.
On a Qt and/or XD platform, `platforms/qt.md` redirects here, so these rules
apply to that work as well.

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
- This governs code you add; do not sweep existing definitions for it.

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
