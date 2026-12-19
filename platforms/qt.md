# Platform: qt

Lang-rules: cpp, qmake, doxygen

Stack-specific addenda for Qt / C++ projects (qmake `.pro` builds,
`QObject` test fixtures run through `QTest`). Load this file in
addition to `../AGENTS.md` whenever a consumer's root `AGENTS.md`
declares `platform: qt`. Everything below is *added to* the generic
rules — nothing here replaces a generic rule.

The `Lang-rules:` line above is binding: per `../AGENTS.md`, it makes
`lang/cpp.md`, `lang/qmake.md` and `lang/doxygen.md` part of the active rule
set: read and memorize all three before writing any C++, qmake-script, or
doc-comment here.

## Read now, before following any rule below

FIRST, at the very start of every session and before acting on any other rule
in this file (before the intent index and before any keyword redirect), read
each file listed here this turn and hold its rules active for the WHOLE
session. These are eager, always-on rule sets, NOT lazy "about to <act>"
redirects that wait for a matching action and NOT prompt-triggered keywords:
they apply from the first turn to the last, to every comment, every wait, and
so on. Skipping this up-front read — or deferring one of these files until its
subject happens to come up — is itself a rule break. Memorize them the same way
as any other rules file (see the memorize discipline under the intent index),
and re-read on the same staleness check.

~/AGENT-tools/lang/qmake.md

## User-facing qmake names

Do not prefix user-facing qmake options, variables, or functions with `xd_`.
Name them for their purpose, using an established Qt prefix when appropriate.
The build handler and its related interfaces are exempt from this rule.

## Redistribute XD OpenSSL for HTTPS

When an XD app uses HTTPS and its QtNetwork loads OpenSSL dynamically, copy
XD's OpenSSL libraries beside the executable with `copyOpenSSL()`. XD's
QtNetwork loads only XD's own OpenSSL unless XD was built with
`QT_CONFIG += openssl_system`. It looks beside the executable first. Warn
when the copy finds no libraries, since HTTPS otherwise fails at run time.

When QtNetwork was built with both `qt_static` and `qt_static_openssl`, its
OpenSSL is linked into the static build and does not need those shared files.
`qt_static` alone does not select static OpenSSL.

## Qt vs XD detection

The Qt on this machine is one of two builds: stock upstream Qt, or the
project's in-house **XD** fork. The XD fork ships extras the stock
build lacks — most visibly the `qExpect(...)` fluent test matcher and
the multi-fixture `QTest::TestProvider` runner — all gated behind the
`QT_HAS_XD` feature macro. Which build is present decides what test
code may use, so determine it once at the start of a turn and remember
the answer as `$isXD`.

Treat the installed Qt as XD when EITHER signal holds:

- **It names itself XD.** The version banner carries the `XD` token —
  check `qmake -v` and `qmake -query QT_VERSION` (at compile time the
  same shows up in `QT_VERSION_STR`).
- **An `XD-mini.pro` file is present.** The fork carries a file named
  exactly `XD-mini.pro`; finding one in the Qt tree (or the source
  checkout the build came from) proves XD:

      find "$(qmake -query QT_INSTALL_PREFIX)" -name XD-mini.pro

If neither signal holds it is stock Qt, and `$isXD` is false.

In C++ the same fact is available at compile time as the
`QT_HAS_XD(major, minor, patch)` macro (see `tests/src/test-helpers.cpp`,
which uses it to pick the runner). Code that must build on both guards
every XD-only API behind `#if defined(QT_HAS_XD)` with a stock-Qt
`#else` fallback.

## Usage detection

Before anything that depends on Qt or XD being present — most concretely,
deciding whether a cross-build or a Wine run must have XD forwarded (see
`~/AGENT-tools/docker/wine/wine.md`) — first detect whether the target even uses
Qt and/or XD:

- **Uses Qt** when its build pulls Qt in: a `.pro`/`.pri` with `QT +=`, a
  `CMakeLists.txt` with `find_package(Qt...)`, or sources including `<Q...>`
  headers. No Qt usage → no Qt/XD forward is needed.
- **Uses XD** (the fork) rather than stock Qt when the [Qt vs XD
  detection](#qt-vs-xd-detection) signals hold — `load(extras)` / an
  `XD-mini.pro` / `QT_HAS_XD` / an `XD`-tagged `qmake -v`.

For exactly how the two builds differ and how to set `$isXD`, see [Qt vs XD
detection](#qt-vs-xd-detection). **We prefer XD-style code whenever possible**
(the fork's `qExpect`, `QTest::TestProvider`, `qMove`, and the rest); write to
stock Qt only when the code must also build against it, and then guard every
XD-only API behind `#if defined(QT_HAS_XD)`.

## Cross-platform by default

Every change must build and behave the same across a project's target
platforms. The default is portable logic; platform-specific code is the
guarded exception, never the design. A mechanism that only exists on the
host you happen to run on — an `LD_PRELOAD` interposer, a hand-edit of
`/etc/hosts`, a Linux-only `prctl`, a Win32-only registry poke — is not a
solution, it is a portability bug, even when it makes the task at hand pass.

- Prefer a portable interface (Qt/XD first — see the next rule — then a
  standard-library or in-project one) that already works everywhere over any
  host-specific trick. If reaching a goal seems to "need" a host-only
  mechanism, that is the cue to find the portable design, not to reach for the
  trick.
- When some behaviour genuinely differs per platform, keep the logic itself
  portable and push the divergence behind the narrowest `#if defined(Q_OS_...)`
  guard that fits, with a working path for every other platform — never a
  single-platform branch that silently no-ops or breaks elsewhere.
- Changing machine-wide state (the hosts file, the system trust store, the
  registry, another process's environment) is allowed only through an existing,
  already-cross-platform project helper — never by open-coding a host-specific
  edit in new code.
- The one way past this rule is the user explicitly allowing a specific
  non-portable case; then confine it as above and note at the site that the
  user sanctioned it and why no portable form exists.

## Reach for a Qt or XD interface before the platform's own API

This rule-set targets calls into a host-platform API (a POSIX and/or
Linux syscall, a Win32 call, a bare libc facility) made from code that
Qt and/or the XD fork could carry instead. Qt exists to abstract those
facilities across every OS it supports, so reaching past it to the raw
API ties the code to one platform, drops Qt's own error handling and
signal-safety wrappers, and on the XD fork skips the pointer-safety
shims the memory-safe build depends on.

- When Qt and/or XD already exposes an interface for a facility, call
  that interface, not the raw platform API. Pausing for a while is
  `QThread::sleep` and/or `msleep`, not `nanosleep` and/or `usleep`;
  reading elapsed time is `QElapsedTimer`, not `clock_gettime`; a file
  delete is `QFile::remove`, not `unlink`; a listening socket is a
  `QTcpServer`, not a hand-rolled `socket` + `bind` + `listen`.
- A low-level call Qt wraps only in a private header still counts:
  prefer the `qt_safe_*` family (`qt_safe_open`, `qt_safe_pipe`,
  `qt_safe_dup`, and the rest that live in `qcore_unix_p.h`) over the
  bare libc call, since those retry on `EINTR` (interrupted syscall)
  and set close-on-exec the way the rest of Qt expects.
- When what you need is an adjustment to a child process between
  `fork` and `exec` (a working-directory switch, a signal-disposition
  reset, a parent-death-signal request), make it inside the
  `QProcess::setupChildProcess()` hook that runs there, rather than
  driving the `fork`/`exec` yourself. That hook IS the Qt/XD interface
  for the job, and the raw platform call belongs only inside it.
- Only when neither Qt nor XD offers any interface for a facility may
  the code call the platform API directly. Note it in a short comment
  at the call site that names the absent interface, keep the call
  behind the narrowest `#if defined(Q_OS_...)` guard that fits, and
  where the spot allows only async-signal-safe primitives (inside a
  post-`fork` hook, say) use the platform's own, since no Qt wrapper
  is legal there.

## New logic: reach for `QLL(...)` before `QStringLiteral`/`QLatin1String`

XD defines `typedef QLatin1Literal QLL;` (in `qstring.h`), a short spelling of
`QLatin1String` — a non-allocating Latin-1 view over a string literal. In NEW logic
(anything the fork adds on top of a pristine Qt file), write `QLL("text")` instead of
`QStringLiteral("text")` or `QLatin1String("text")`: it is the shorter, project-preferred
form, and it allocates nothing where a `QLatin1String` already suffices (comparisons,
`startsWith`/`endsWith`, `==`, concatenation and building a `QString`, keys/sections).

- **This is a type change, not a pure rename — verify it compiles.** `QLL` is a
  `QLatin1String`, not a `QString`. It has no `QString` methods: `QStringLiteral("%1
  %2").arg(...)`, `.split()`, `.toUpper()`, `.mid()`, etc. do NOT exist on `QLL`. Where
  the literal is the receiver of a `QString` method, keep a real `QString` (wrap as
  `QString(QLL("…"))` or leave the `QStringLiteral`) rather than breaking the build.
- Where the literal only needs to be a Latin-1 view — a `QString` operand, a `contains`/
  `startsWith` argument, appended into a `QString`, returned where a `QString` is built
  from it — `QLL` is the right call and drops an allocation versus `QStringLiteral`.
- Leave pristine Qt code alone: only the fork's own added lines switch to `QLL`; do not
  sweep upstream `QStringLiteral`/`QLatin1String` uses in code the fork did not introduce.

## XD's `Q_IF(cond)` and `Q_IF_X(cond, where, what)`

XD's `qglobal.h` defines two asserts that also work as an `if`: in a debug
build, a false `cond` prints the same message `Q_ASSERT(cond)` or
`Q_ASSERT_X(cond, where, what)` would, and in every build (release included)
the body runs only while `cond` holds. Hence a broken assumption is reported
in debug, and is still harmless in release, where `Q_ASSERT` compiles away:

    Q_IF_X(emitter != Q_NULLPTR, "Runner::post", "a result is posted once")
    {
        emitter->deleteLater();
        emitter = Q_NULLPTR;
    }

`Q_IF(cond)` is the same without the location and message:
`Q_IF(context->thread) { ... }`.

## XD's `QAtomicFlags`

`QAtomicFlags<FlagType, IntType = int>` (`qatomicflags.h`) treats one atomic
integer as a set of flags, each an enum value of `FlagType`; hence one word
holds many atomic booleans. `QBasicAtomicFlags` is the same without a
constructor, for a static (`Q_BASIC_ATOMIC_FLAGS(0)`). `QAtomicFlagsLax` and
`QBasicAtomicFlagsLax` (`qatomicflagslax.h`) are their copies with the
memory-order default turned around (see "Use the `Lax` methods only where the
caller knows a flag guards nothing"). `qglobal.h` reaches `qatomicflags.h`
through `QSharedPointer`; hence include `qatomicflagslax.h` only in a file that
uses those copies.

### Check a cleared flag with `excludes()`, never `!includes()`

Write `flags.excludes(Flag)`, not `!flags.includes(Flag)`: `excludes()` is the
check for a flag that is not set (for a value of several bits, not all of them
set), and reads as what the code asks. The same holds for `excludesLax()`
against `!includesLax()`.

### Which method does what

- `includes()` and `excludes()` check a flag; `toInt()` gives the whole word.
- `append()` sets a flag and `remove()` clears it, both lock-free; each returns
  whether this call changed it, hence it tells the one thread that won a race
  to flip it. `setIf(condition, Flag)` is `append()` or `remove()` by
  `condition`.
- `replace(before, after)` clears the `before` bits and sets the `after` bits
  in one atomic step.
- These methods synchronize with other threads. `append()`, `remove()`,
  `setIf()` and `replace()` use ordered (acquire and release) order: what the
  thread wrote before the call reaches every thread that then sees the change
  with `includes()`, and what it does after the call stays after it.
  `includes()`, `excludes()` and `toInt()` read with acquire order.
- Each has a `Lax` twin (`includesLax()`, `appendLax()`, and so on) that does
  the same with relaxed order: still atomic, and still telling the one thread
  that won the race, but it orders no other read or write.
- `storeUnsafe()` writes the raw word with no regard for other threads; use it
  only to initialize.
- A flag is never zero: zero means no flag is set, and the checks do not
  support it.
- Only `append()` and `remove()` (and their `Lax` twins) are safe without a
  mutex for a decision that has to see another thread's latest write; any
  other check-then-act sequence either works with what a relaxed read may
  miss, or holds a mutex.

### Use the `Lax` methods only where the caller knows a flag guards nothing

The plain methods are the default, since a class that holds a flag cannot know
what other threads write along with it. Switch a call site to the `Lax` twins
only when that site knows the flag orders no other data, for example:

- only its own thread sets and reads the flag;
- the flag is the whole change (a setting that is on or off), and the code
  that tests it reads nothing that another thread wrote along with it.

The `Lax` twins then let the compiler and the CPU skip the ordering (fewer
barriers on ARM; on x86 the same instructions, and only the compiler gains).

When every use of one flag word qualifies (a class's own state, used by its
own thread only, or state that a mutex already guards), declare it as
`QAtomicFlagsLax` (or `QBasicAtomicFlagsLax` for a static) instead: there the
plain methods are the relaxed ones, and the ordered ones carry a `Sync`
suffix; hence the calls need no `Lax` suffix each.
Never mix the two forms on one flag to publish data: an acquire read pairs
only with a release write, hence a plain `includes()` of a flag that the
writer set with `appendLax()` still promises nothing about the writer's other
data.

### Mark a one-time job in progress before its work starts

A job that one thread runs while the others wait for it (a lazy setup, a cache
filled once) takes two flags: an in-progress flag (`RunningFlag` below) and a
done flag (`DoneFlag`). The in-progress flag replaces a mutex around the job,
and the done flag publishes the job's results; hence both flags use the plain
methods, never their `Lax` twins.

- The thread that starts the job calls `append()` on the in-progress flag
  before any of the work; only the thread whose `append()` returns `true` runs
  the work.
- Once the work succeeded, the thread appends the done flag and leaves the
  in-progress flag set forever, unless something requires its removal (see
  "Otherwise" below). Hence every later `append()` of it fails, and
  the thread that wins it never needs to check the done flag again: no other
  thread can have finished the job before it.
- When the work failed, the thread removes the in-progress flag and appends no
  done flag; hence a later caller may run the job again.
- Every other thread waits while the in-progress flag is set and the done flag
  is not, then reads the done flag for the outcome.

      if (flags.includes(DoneFlag)) {
          return true;
      }
      if ( ! flags.append(RunningFlag)) {
          while (flags.includes(RunningFlag) && flags.excludes(DoneFlag)) {
              QThread::yieldCurrentThread();
          }
          return flags.includes(DoneFlag);
      }
      if ( ! runJob()) {
          flags.remove(RunningFlag);
          return false;
      }
      flags.append(DoneFlag);
      return true;

Otherwise, only when something requires removing the in-progress flag after a
success too, the thread whose `append()` wins checks the done flag again
right after it, and skips the work (removing the in-progress flag) when it is
set.
The two steps are lock-free; hence a late thread can win the job a second time
when the work ends between them:

* the late thread reads the done flag, which is not set yet;
* the thread at work appends the done flag and removes the in-progress flag;
* the late thread's `append()` of the in-progress flag then wins.

At the end of the work, that thread appends the done flag and removes the
in-progress flag in one atomic step, `flags.replace(RunningFlag, DoneFlag)`;
hence no other thread sees both flags cleared, or both set, in between. Use
`replace()` wherever one flag must be appended and another removed at once.
The re-check stays: the late thread's read of the done flag comes before that
step, and its `append()` after it.

## `QObjectPrivate::get`-style private accessors: two overloads, const FIRST

The Qt idiom for reaching a type's private object without making every consumer a
`friend` is a static `get()` on the Private that returns the private for a given
public object -- `QObjectPrivate::get(QObject *)`, and the same shape for any
`QSharedData`-backed value type (`QDnsHostAddressRecordPrivate::get(QDnsHostAddressRecord &)`).
When you write (or copy) one, always provide BOTH overloads, `const` one first:

    static const FooPrivate *get(const Foo &f) { return f.d.data(); }   // const FIRST
    static FooPrivate       *get(Foo &f)       { return f.d.data(); }

- **Order matters for const:** the `const` overload (const public in, const private
  out) MUST be declared before the non-`const` one, or some supported compilers
  misresolve a call made from a `const` context to the non-`const` overload and then
  error about calling non-`const` from `const`. The general rule and its rationale
  live in `lang/cpp.md` ("Order matters for const"); this is its Qt-idiom instance.
- Prefer this to spreading `friend`s: the public type friends ONLY its own Private
  (which owns `get`), and any code that must fill or read the private goes through
  `FooPrivate::get(obj)` -- it need not be a `friend` itself. Do not add an unrelated
  consumer class to a value type's `friend` list when `get()` will do.

## A QObject freed while others still hold a QPointer to it → `detachSharedRefCount()`

When a QObject subclass's destructor is about to free state that another
object might still reach through a `QPointer`/`QWeakPointer` back to it --
the classic case is a connection torn down while replies elsewhere still
hold a `QPointer` to it and call into it from their own destructor -- null
those guards FIRST. Call the protected `QObject::detachSharedRefCount()` at
the top of the subclass destructor: it forwards to
`QObjectPrivate::detachSharedRefCount()`, which sets every `QPointer` /
`QWeakPointer` to this object to null at once, so a follower reads null and
skips the stale access instead of dereferencing freed memory.

- `~QObject` already calls it, but only AFTER the subclass destructor body
  runs; calling it yourself at the START of that destructor closes the
  window the subclass itself opens.
- It is idempotent (it returns early once the shared ref-count is already
  zero), so the base destructor's later call is a safe no-op.
- This is the memory-safe teardown path. Do not instead leave the guard
  non-null and trust destruction order to save you: it does not under
  threads, and a memory-safe compiler turns that race into a hard fault.

## Hold an object another thread may delete in a `QSharedPointer`

When code hands an object to another thread (moves it there, posts calls to
it, or shares it), that thread may delete it, directly or through a
`deleteLater()` its event loop then processes, while this side still holds it.
A raw pointer kept across that handoff cannot tell whether the object still
exists.

- Hold such an object in a `QSharedPointer` (on XD, a `QRef` where one is
  handed out), in every place that keeps it beyond the handoff; never in a raw
  `T *`. A `QPointer` is not enough across threads either: another thread can
  delete the object between the check for null and the use.
- A pointer that this side drops at the handoff itself (it posts the last
  call, posts the deletion, then sets the pointer to null) may stay raw: it is
  never read after the other thread may delete the object. Guard that one
  handoff with `Q_IF_X(<pointer> != Q_NULLPTR, ...)`, which asserts in a debug
  build and still skips a second handoff in release.
- Give a `QObject` that lives in another thread the deleter
  `&QObject::deleteLater`, as in
  `QSharedPointer<T>(new T, &QObject::deleteLater)`. Whichever thread drops
  the last reference, the deletion then runs in the object's own thread.
- A `QThread` cannot own such an object as its parent: Qt refuses a parent in
  another thread.
- On XD, a parent counts as one more strong reference of a child that a
  `QSharedPointer` holds: `setParent()` adds to the child's strong count, and
  the parent's deletion of its children drops that reference instead of
  deleting the child. Hence the child's deleter runs once the last of the
  parent and the `QSharedPointer`s lets go. The parent must live in the
  child's thread (`setParent()` refuses a parent of another thread), and the
  child then shows in the parent's `children()` and sends the parent
  `QEvent::ChildAdded`.
- Hand work off by posting it (a queued `QMetaObject::invokeMethod()`) before
  dropping this side's reference: events posted to one object run in the order
  they were posted, hence the posted call runs before the deletion it is
  followed by.
- Let the owners' references decide the object's end; the object does not
  delete itself (no `deleteLater()` or `delete this` in its own slot) while
  another holder may still use it.

## A getter of a `QPointer` member returns the `QPointer`, not its raw pointer

In code you write or add, a getter that hands out an object held in a
`QPointer<T>` member returns `QPointer<T>` (by value), not `member.data()` as
a bare `T *`:

    // WRONG                                // RIGHT
    inline T *widget() const {              inline QPointer<T> widget() const {
        return m_widget.data();                 return m_widget;
    }                                       }

- The returned guard goes null by itself once the object is deleted, so a
  caller that keeps it, or reads it after the object died, sees null instead
  of a dangling pointer. A bare `T *` loses that the moment it leaves the
  getter.
- It costs callers nothing: `QPointer<T>` converts to `T *` implicitly, so
  `if (T *t = obj.widget())`, `->`, and passing it on as `T *` all still work.
- Return a true raw pointer only when one is really needed (an ABI or API
  that must stay `T *`, an override of a virtual returning `T *`, a hot path
  measured to matter). When unsure whether a raw pointer is needed, ask the
  user instead of picking one.
- This governs new code; it does not ask for sweeping existing getters.

## Signal flow: what reaching a slot depends on (and stop work before you signal)

Emitting a signal either passes what it carries INSTANTLY to the thing receiving the signal (a direct
connection -- the slot runs synchronously inside the emit) or CAPTURES it as a queued event (a queued
or cross-thread connection -- the slot runs later from the event loop). Two lifetime consequences
follow:

- A signal can NOT fire from an object after it is deleted, since `~QObject` clears all the object's
  signals (its connections) -- so nothing new is emitted once destruction reaches the base `QObject`.
- But even if the object gets deleted, a signal ALREADY emitted may continue to reach its
  destination: a queued emission is a posted event that still arrives after the sender is gone. So a
  deletion does not un-send an in-flight signal, and disconnecting the sender does not recall one that
  is already queued.

Destruction runs derived-first and `~QObject` severs connections LAST, so a base class's destructor
can still emit with slots connected -- but from a half-torn-down object whose derived parts are gone.
If the base class emits that signal through something like `abort()`, the object should emit it
BEFORE the parent (base) destructor would -- i.e. from its OWN most-derived destructor, while its
fields are still valid -- so a slot that needs the derived object (or the sender's identity in a
lookup) is not handed a corpse. That application is the teardown rule below.

- **Stop the object's current work before it signals.** Sending and receiving are work; the object
  must cancel both -- flush/clear the send side, close the receive side -- BEFORE it emits its final
  state signal, so we prevent conflicts: the slot never acts on still-in-flight state. A socket's
  `abort()` does this in the right order -- it clears the write buffer and closes (stopping send and
  receive) and only THEN emits `disconnected()`.

## Teardown signals: finish the object while it's alive; never blanket-disconnect to hush them

A QObject can emit during its own destruction. `~QObject` severs connections LAST (after every
derived destructor has run), so a base-class destructor that tears the object down still emits
with slots connected -- e.g. `QAbstractSocket::~QAbstractSocket()` calls `abort()` on a still-open
socket, which emits `disconnected()`/`stateChanged()`. That late signal fires from a HALF-destroyed
object (the derived parts -- `QSslSocket`, etc. -- are already gone, so a `qobject_cast` back to the
derived type in the slot returns null) and often into inconsistent peer/owner state (a container
mid-teardown), which is how "impossible" lookups on the emitter (`indexOf(socket)`, a map keyed by
`sender()`) suddenly miss and trip an assert.

- **Do NOT `QObject::disconnect(obj, 0, 0, 0)` (or `obj->disconnect()`) just to suppress those
  teardown signals.** It is a blunt instrument: it destroys legitimate signalling, and it does not
  even reliably work -- a signal already emitted with a queued/`Qt::QueuedConnection` delivery is a
  posted event that still reaches its receiver after the sender is gone (Qt carries queued emissions
  across the emitter's deletion). Silencing the source is the wrong lever.
- **Instead, fix it in the object's OWN most-derived destructor: perform the teardown there (while
  the full derived object is still valid) so the final signal is emitted on a live object and the
  base destructor finds nothing left to emit.** For a `QSslSocket`, abort at the TOP of
  `~QSslSocket` (before it deletes `plainSocket` / the vtable drops to the base) when still
  connected: `abort()` clears the write buffer and closes synchronously, reaching `UnconnectedState`
  and emitting its last `disconnected()` NOW, on a valid `QSslSocket` -- so `~QAbstractSocket` then
  sees `UnconnectedState` and does not re-abort/emit from a half-destroyed object. (Use `abort()`,
  not `close()`: `close()` with bytes still queued only reaches `ClosingState` and defers the abort
  into the base destructor -- the exact late-emit you are avoiding.)
- **Put it in the destructor, not in an external owner's teardown.** Making the OWNER abort the
  object during the owner's own destruction (e.g. a connection aborting its socket in the
  connection's `~dtor` before `delete`) is worse, not better: the object is still fully wired to a
  live-but-tearing-down owner, so the synchronous `disconnected()` re-enters the owner's slot, which
  tries to keep operating (reconnect / start the next request) and hangs. Verified: the
  own-destructor fix passes the full suite; the owner-aborts-first variant times out. The object's
  most-derived destructor is the one spot where it is alive enough to emit cleanly yet done enough
  that no one restarts it.

## Emit `destroyed()` early when its listeners need the whole object

On XD, a class's own destructor may emit `destroyed()` itself, as its first
step, through `QObjectPrivate::emitDestroyed()` (`d->emitDestroyed()` in a
class whose private derives `QObjectPrivate`). It emits once: `~QObject` then
finds it emitted and skips it. Use it when a listener of `destroyed()` needs
more than the object's address:

- The listener finds the object's entry through the derived class's own state,
  such as an id or a key it holds; hence one lookup by that id instead of a scan
  by address (a protocol handler finds the stream of a dying network reply by
  its stream id).
- The listener casts the object back to its derived type, or calls into it;
  emitted from `~QObject`, the derived parts are already gone.
- The listener compares a `QPointer` of its own against the object: until the
  early emit ends, every `QPointer` to it is still non-null.
- Emit it before the destructor tears anything down (as `QRemoteUser` does), and
  never let a listener delete the object; its destructor is already running.

## `qobject_cast` through an XD decorator (`QObjectDecor`) reaches its decoratee

An XD decorator (any `QObjectDecor` subclass, for example `QEventDispatcherLazy`
or `QEventDispatcherDecor`) stands in for another object, its decoratee. A
`qobject_cast` to the decoratee's class works on the decorator itself, so do not
unwrap it by hand first:

- `qobject_cast<T *>(decorator)` (through `QMetaObject::cast()`) first checks
  the decorator's own class. When that does not match and `T` is not a decorator
  class itself, it returns the decorator's `decorCast(<the object>, <T's
  meta-object>)`, which loads the decoratee through `toDecoratee()` and returns
  it when it inherits `T`. So
  `qobject_cast<QEventDispatcherWin32 *>(QAbstractEventDispatcher::instance())`
  is meant to find the Win32 dispatcher even while a `QEventDispatcherDecor` is
  installed.
- A loaded decoratee is cast the same way, starting from its decorator's class:
  when `T` is a class the decorator has (even one both share, such as `QObject`
  or `QAbstractEventDispatcher`), `qobject_cast<T *>(decoratee)` returns the
  decorator, not the decoratee. Only a class the decorator lacks reaches the
  decoratee itself, through `decorCast()`.
- So a decorator (or loader) that must cast-check the object it loads does that
  cast before handing the object to `postDecorLoad()` (which gives it the
  decorator's laziness resolver and sets `isDecoratee`), never after, else the
  cast routes back to the decorator. `QEventDispatcherDecor::postDecorLoad()`
  does exactly that for its `systemDefault()`.
- `QObjectPrivate::get()` on a decorator (or on its decoratee) loads the
  decoratee first, just like `toDecoratee()` does: reading the private resolves
  the laziness. So a `QObjectPrivate::get()` never needs a `toDecoratee()` call
  before it, and code that already calls `QObjectPrivate::get()` (as
  `decorCast()` does) should not add one.
- Code that needs the pure decoratee gets it that way, even though that loses
  whatever the decorator's own virtual overrides do (calls on the returned
  object skip the decorator).
- When a decorator must never hand its decoratee out like that, its class
  overrides `decorCast()`, returning `nullptr` (the cast then fails), or
  deciding per target class.
- Writing `if (Decor *d = qobject_cast<Decor *>(x)) x = d->toDecoratee();`
  before a cast is therefore dead weight: leave the plain cast.

## A decorator's signal reaches the decoratee's signal of the same index, with the emitter's argv as is

A dissolved decorator (`QObjectLazy`) shares its decoratee's private, so its
connection list is the decoratee's. A signal emitted on the decorator
activates, by method index, whatever signal the decoratee holds at that index,
and the receivers get the emitter's `argv` unchanged. When the decorator
extends a class whose signal at that index has FEWER parameters than the
decoratee's, the receivers read slots the emitter never passed:

- A parameterless signal (moc's `activate(this, &staticMetaObject, <i>,
  Q_NULLPTR)`) hands the receivers `QMetaObject::activate()`'s one-slot
  `empty_argv`, so a receiver reading slot 1 reads past its end: zeroed padding
  under Fil-C (a null `QVariant` of a string type), stack garbage natively.
- `QSignalSpy` copies every argument into a `QVariant` DURING the emission
  (it is direct-connected), from the slot the emitter passed. So an
  argument's lifetime is never the problem (a temporary would do); a slot the
  emitter did not pass is. A spy made from a pointer-to-member takes its
  parameter list from THAT signal (as Qt 6 does), not from the method the
  spied object holds at the same index, so spying a decoratee typed as the
  decorator's base records the base signal's shape; spy the decoratee's own
  signal to see what the redirect delivers.
- A test that must exercise such a cross-signature redirect emits by index
  with an `argv` shaped for the signal the RECEIVERS see, and asserts on the
  value it passed:

      QString payload(QLL("<value>"));
      void *argv[] = { Q_NULLPTR, &payload };
      QMetaMethod signal = QMetaMethod::fromSignal(&<Base>::<signal>);
      QMetaObject::activate(&decor, signal.methodIndex(), argv);
      // ... later, on the decoratee's spy:
      qExpect(spy[0][0].value<QString>())->toEqual(QLL("<value>"));

  An assertion on a slot the emitter never passed (such as
  `qExpect(arg)->Not->toBeNull()` after a bare `decor.<signal>()`) tests
  undefined behavior, and only passes natively by luck.

## Lay a `connect()` call out by pairs, the connection type on its own line

When a `QObject::connect()` (or `disconnect()`) call does not fit one line,
break it between its pairs, never inside one: the sender and its signal share
the first line, the receiver and its slot (or member) share the next, and a
connection type, when the call passes one, sits on a line of its own. Each
line starts under the first argument; hence a reader sees at a glance what
connects to what, and whether the call is queued or direct.

    QObject::connect(emitter, SIGNAL(ready(QString)),
                     receiver, member,
                     Qt::QueuedConnection);
    QObject::connect(socket, &QAbstractSocket::disconnected,
                     this, &Client::reconnect);

- A call without a connection type whose two pairs fit within 80 columns
  stays on one line.
- A call that passes a connection type puts it on its own line, even when the
  whole call would fit one.
- This governs the calls the fork adds or edits; pristine upstream calls keep
  their layout.

## Prefer `Q_D(Class)` / `Q_Q(Class)` over a bare `d_func()` / `q_func()`

Inside a member function that needs its OWN private (or a private that needs
its owner), take the pointer once through the macro and use the local
afterwards: write `Q_D(QHttpNetworkConnection);` then `d->...`, never a
repeated `d_func()->...` at each use. The macro names the type, declares the
`d` (or `q`) local, and reads the way the rest of Qt/XD does; scattered
`d_func()`/`q_func()` calls re-fetch the same pointer and read as noise.

- This covers accessing THIS object's own private only. Reaching ANOTHER
  object's private (`other->d_func()`) is a different thing the macro does
  not cover -- and prefer a public/protected method on that object (see
  `detachSharedRefCount()` above) over poking its private at all.
- When you touch a member function that spells `d_func()`/`q_func()` inline
  for its own private, switch it to `Q_D`/`Q_Q` in the same change.

## The user force-pushes XD after a history rewrite

After a fold or another rewrite of XD's history, the user force-pushes it on
their own. A reply, report, or `Still open` list never mentions that push.

## A new file follows the naming of the module it joins

`lang/cpp.md`'s "Name a new file with `-` between its words, one content per
file" applies in Qt and/or XD only to a new module: a library, plugin, tool, or
test project that is new as a whole. A new file added to a module that already
exists follows that module's own naming, which in Qt and XD glues the words
together (`qnetworkreplyhttpimpl_p.h`, `qhostinfo_unix.cpp`), and its layout of
classes per file.

- Tell a new module from an existing one by its existing files: a module whose
  files already join their words with `-` (such as `src/plugins-static/*` and
  `src/tools/format`) is new, and its new files take the `-` form; a module
  whose files glue their words follows that form.
- Unless the user explicitly asks to rename existing files, a rename never
  turns an existing module's files to the `-` form.

## Licensing

XD's own additions ship under the Apache License 2.0 (section 3 of the root
`LICENSE.txt`); the header of each file XD adds states that, in one of two
forms.

- Every file of a new module (a library, plugin, tool, or test project that
  XD adds as a whole) starts with an SPDX header, in the file's own comment
  syntax (`//` in C and C++, `#` in a `.pro`, `.pri`, or `.prf`):

      // Copyright (C) 2015 The XD Company Ltd.
      // SPDX-License-Identifier: Apache-2.0

- A file that XD adds to a pre-existing module starts with the long Apache 2.0
  block that the module's other XD files carry, as in QtRemote:

      /****************************************************************************
      **
      ** Copyright (C) 2015 The XD Company Ltd.
      **
      ** This file is part of the <Module> module of the XD Toolkit.
      **
      ** $QT_BEGIN_LICENSE:APACHE2$
      **
      ** Licensed under the Apache License, Version 2.0 (the "License");
      ** you may not use this file except in compliance with the License.
      ** You may obtain a copy of the License at
      **
      **     http://www.apache.org/licenses/LICENSE-2.0
      **
      ** Unless required by applicable law or agreed to in writing, software
      ** distributed under the License is distributed on an "AS IS" BASIS,
      ** WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
      ** See the License for the specific language governing permissions and
      ** limitations under the License.
      **
      ** $QT_END_LICENSE$
      **
      ****************************************************************************/

  In a file under `tests/`, only the module line differs: it reads
  `** This file is part of the test suite of the XD Toolkit.`
- A file that XD adds never takes an LGPL block (`$QT_BEGIN_LICENSE:LGPL21$`
  and the like): that block belongs to the files that came from upstream Qt,
  whose headers follow Rule 6 of `~/AGENT-tools/clean-room.md`.

## Threading

Rules for code that more than one thread runs.

### QObject

An object's thread affinity (the thread `QObject::thread()` names) is not the
thread that runs a call on it; a call made from another thread touches the
object's state from that other thread.

- `setParent()` runs in whatever thread called `setParent()`, and it appends
  to the new parent's `children()` list. If that is not the parent's thread
  while the parent's thread is running, the append races with that thread's
  own use of the list. Hence call `setParent()` from the parent's own thread,
  or post the call into that thread (a queued `QMetaObject::invokeMethod()`).
- `setParent()` also sends the parent `QEvent::ChildAdded` (and the old parent
  `QEvent::ChildRemoved`) with `sendEvent()`, which a debug build asserts on
  when it runs in another thread than the parent's. It sends neither event
  while the child's `sendChildEvents` or the parent's `receiveChildEvents` is
  off, which is why XD's `QThreadSlotable` turns off its own
  `receiveChildEvents`.

## Networking

Rules for network code: the QtNetwork module, and the protocol servers and
clients that test helpers implement on top of it.

### IPv6 versus IPv4

IPv6 differs from IPv4 only at the socket layer: the address family and the
address form, which `QHostAddress`, `QTcpSocket`, `QUdpSocket` and
`QTcpServer` already handle for both. Hence a feature that works over IPv4 is
the same feature over IPv6, and its IPv6 side is part of it, never a separate
piece of work.

- When code supports a feature over IPv4, give it the IPv6 side in the same
  change, without asking and without listing it as an open question. This
  holds for a protocol's IPv6 form of a command that only carries an address
  differently: an FTP server that answers PORT and PASV also answers EPRT and
  EPSV, a SOCKS5 proxy that takes an IPv4 target also takes an IPv6 one, and a
  DNS stand-in that serves A records also serves AAAA records.
- Share the logic between both families: parse the address in its own form,
  then hand it to the one path that connects, listens, or relays; never a
  second copy of that path per family.
- Bind and dial by the family the peer uses (for example, a data listener on
  the control connection's own address), not by a fixed IPv4 loopback.
- A behavior that one row of a test must lack on purpose (such as a server
  without the IPv6 form of a command, which the test names) is a switch on
  that one listener; every other listener keeps the full support.

## Testing

### Formatter cases use invented code

For formatter fixtures and test cases, write invented code with arbitrary,
appropriate names that reproduces each reported behavior. Keep the relevant
syntax and layout, and avoid copying the user's source code into the tests.

### Format tool outputs use forward slashes

Output paths from the format tool (diagnostics, prompt files, usage guides,
templates, and unit tests) must always use forward slashes (`/`), never `\` or
`\\`.

### Run the format tool in `--ai` mode on the requested scope

When a request asks for the format tool's `--ai` mode, run it on the full files
and/or paths that the request names. Do not narrow it to changed lines with
`--git`, `-L`, or another diff range unless the user explicitly asks for that
scope. Handle every request the run reports before finishing.

Everything about writing, marking, building, and running tests lives in the
subsections below.

### One behaviour per slot, said in the slot's name

Each test is a private slot on a `QObject` fixture. Name the slot for
the member under test and the behaviour it pins, joined by `_should`:

    void testMyFunc_shouldReturnEmptyBeforeParse() { ... }

- The `MyFunc` half is the C++ member being exercised (`parse`,
  `pomPath`, `Constructor`, `Destructor`, ...). The
  `_should<Behaviour>` half states the expected outcome. The name
  carries the "should", so the intent is readable from the test list
  alone — do not restate it in a separate comment.
- Do NOT restate that behaviour in the doc-comment. A bare
  `/// Should return empty.` above a vague name splits one fact across
  an unhelpful name and a floating line; the name carries the "should",
  and the `///` doc-comment below exists only for detail the name
  cannot hold.

### The `///` doc-comment, only when the name can't carry it

A slot name is one short phrase; some cases need more (a caveat, why a
real drive is skipped, what "pin" means here). For those — and only
those — add a leading `///` doc-comment on the slot, shaped:

    /// <the extra detail the name cannot hold>
    void testMyFunc_shouldXyz() { ... }

- Use the `///` doc-comment style (triple slash) — the SAME style the
  helper functions (temp-dir builders, `seedPom`, ...) already use, and
  NOT a `// --` prefix. Write `///` then the detail alone. Do NOT prefix
  it with the member name (no `myFunc():` — the method is already on the
  line right below, so repeating it is noise); open each continuation
  line with a plain `///` too, so the whole block is one doc-comment.
- When the name already says everything, write no comment — the name
  is the documentation. A comment that only echoes the name is noise.
- A short `/// <Group>.` line (for example `/// Path getters.`) may
  head a cluster of related slots to group them; that is about
  grouping, not per-test detail.
- Never tag a comment with a bracketed `[slot]`. Mention the word
  "slot" in the prose ONLY when the test actually triggers one (drives
  the slot and pins its effect); a test that merely pins "the method
  exists" is not triggering a slot, so it names none.

### Use qExpect where available

Which assertion style to write is decided entirely by the build — run
the **Qt vs XD detection** rule above first, then follow `$isXD`:

- **XD Qt (`$isXD` true):** prefer the `qExpect(...)->toXxx()` fluent
  matchers — `qExpect(a)->toEqual(b)`, `->toBeTruthy()` / `->toBeFalsy()`,
  `->Not->toBeNull()`, `->toEndWith(x)` / `->toStartWith(x)` /
  `->toBeEmpty()`, `->toBeGreaterOrEqual(n)`. They read as one line and
  give richer failure messages than the bare macros.
  For a fixed context message, use `->withContext("message")` directly.
  Use the callable overload when the message must be built, such as by
  concatenating values.
  Place `->withContext(...)` after the matcher and on its own line. Keep that
  call on one line when it fits within 80 columns:

      qExpect(value)->toBeTruthy()
          ->withContext("message");
- **Stock Qt (`$isXD` false):** `qExpect` does not exist and will not
  compile — fall back to the stock `QTest` macros. Map each matcher
  back: `->toEqual(b)` -> `QCOMPARE(a, b)`; `->toBeTruthy()` /
  `->toBeFalsy()` -> `QVERIFY(x)` / `QVERIFY(!(x))`; `->Not->toBeNull()`
  -> `QVERIFY(p != Q_NULLPTR)`; `->toEndWith(x)` / `->toStartWith(x)` /
  `->toBeEmpty()` -> `QVERIFY(s.endsWith(x))` /
  `QVERIFY(s.startsWith(x))` / `QVERIFY(s.isEmpty())`.

### Running the suite

The test runner is a separate qmake target (`tests/test.pro`) that
re-includes the app's `.pro` minus `main.cpp`. Build and run it with:

    qmake tests/test.pro && make && ./bin/GradleCopy-test-runner

Each `*_test.cpp` registers exactly one fixture via `Q_DECLARE_TEST`
and ends with its own `#include <name.moc>`; keep one fixture per file.

### The XD `tests/auto` auto tests

"Auto tests" (or "the auto tests") means the XD repo's own test tree under
`tests/auto/`, driven by `tests/auto/auto.pro`. Each SUBDIR there tests one
separate Qt module: `corelib` tests QtCore, `gui` tests QtGui, `network` tests
QtNetwork, `sql` tests QtSql, `widgets` tests QtWidgets, `testlib` tests QtTest,
`remote` tests the QtRemote module, and so on (there are also `concurrent`,
`dbus`, `xml`, `opengl`, `printsupport`, and `other`). Under each module subdir
sits one `.pro` per `tst_*` test binary.

So "run the auto tests for module X" means build and run the `tst_*` binaries
under `tests/auto/<X's subdir>` -- NOT `tests/test.pro` (that runner belongs to
the app repos like GradleCopy, above). To scope a run to a set of modules -- for
example only the ones an app's `QT +=` pulls in -- build only those subdirs. Note
the count is large (QtCore's `corelib` alone is a few hundred `tst_*`), so a
scoped, one-at-a-time build/run is normal for a slow toolchain like Fil-C.

#### The module report comes from `tools/qt/gen_report.py`, never by hand

The report of a module's test run (such as `todo/network-report-full.html` for
`tests/auto/network`) is written by `~/AGENT-tools/tools/qt/gen_report.py`:

    python3 ~/AGENT-tools/tools/qt/gen_report.py todo/test-result/<module> todo/<module>-report-full.html <module> [--archive=<label>]

It groups the `tst_*` results by category into collapsible sections and lists
every skip and failure with its reason (identical reasons collapsed as `xN`),
and it names the toolchain and build mode from the logs' `Config:` lines.

- Cache each binary's full output as
  `todo/test-result/<module>/<category>_<test folder>_<binary>.log`: the test
  folder's path below the module, with `/` as `_` (`access_qftp_tst_qftp.log`,
  `bearer_qnetworksession_test_tst_qnetworksession.log`). The script reads
  those, or a `clean-run.log` beside each binary in the build tree, and keeps
  the newest log of each binary. It skips every other name in that folder;
  hence a rerun of single rows (`-functions`, a data tag) gets another name,
  such as `qhostinfo_race_1.log`.
- Run the script again after every run that changes a log, even of one
  binary. Never write a test's totals, skips, or failures into the page by
  hand: a hand-made list loses every skip reason and failing row.
- Hand-written detail goes between `<!-- report-notes: begin -->` and
  `<!-- report-notes: end -->`: which failures are environmental limits and
  which are regressions, what was verified, what stays skipped and why, and
  the review notes (with the `You said`, `I did`, `Why`, and `Solved` labels of
  `report-html.md`, which the script styles). The script carries that region,
  and the `report-history` region below the results, over to each new page.
- When a new run replaces the current results (a new `report-start` window, or
  a new sweep), pass `--archive=<label>` (such as `run of <date>, debug`):
  the previous results then move into the history region as a collapsed
  `Previous status - <label>` block, newest first.
- A layout the page lacks (a new kind of section, a control) goes into the
  script, never into one generated page.

### The per-test WATCHDOG is configurable — raise it, don't skip

Every test *function* runs under a testlib **WatchDog** thread that `qFatal`s
("Test function timed out after ...") and aborts the whole binary if the slot
does not return within a limit — default **5 min** (overridable process-wide by
`QTEST_FUNCTION_TIMEOUT`). This is a SEPARATE budget from any event-loop wait
(`QTestEventLoop::enterLoop`, `QTRY_*`): scaling those with `TestEnv::timeout(ms)`
does NOT touch the watchdog.

The watchdog limit is itself **per-test settable at runtime** — XD's testlib
exposes `QTest::setTimeout(int ms)` (plus `setTimeoutSeconds` / `setTimeoutMinutes`),
and its `updateTimeout()` re-arms the *already-running* WatchDog, so a slot may
raise its own ceiling from its first line. So a genuinely long but correct test
on a slow toolchain (Fil-C, 1 core) must NOT be skipped for "exceeds the 300 s
watchdog" — call, at the top of the slot,

    QTest::setTimeout(TestEnv::timeout(300000));   // scale the 5-min reference limit

which is a no-op on a capable machine (`TestEnv::timeout` returns its argument
when at/above the reference capacity) and gives proportional headroom on a slow
one. Reserve a skip for a limit nothing in the process can move, not this one.

### A `-private` module in `QT` already implies its base module

In a `.pro`/`.pri`, `QT += foo-private` (or `QT = ... foo-private`) already pulls in and
links `foo` -- the private variant depends on the public one. So listing BOTH is
redundant: write `QT = core network-private testlib`, not
`QT = core network network-private testlib`. The same holds for every module --
`core-private` implies `core`, `gui-private` implies `gui`, and so on -- so drop the
bare module name whenever its `-private` is already present on the line.

### Test-generated files stay OUT of the source tree

Anything a test (or a helper process it launches) creates at run time -- upload
scratch, downloaded/STORed data, generated configs, temp caches, a server's
writable working dir -- belongs in an **out-of-source temporary directory**
(`QTemporaryDir`, or `QDir::tempPath()/<tool>-<pid>`), and must be **removed when
the test finishes** (dtor/`QTemporaryDir`, an `aboutToQuit`, or -- for a helper the
harness stops with SIGTERM -- a signal handler that deletes it). It must NEVER be
written under the checkout.

- `QFINDTESTDATA`/`SRCDIR` fixtures resolve INTO the source tree and are
  **read-only**. A server/helper handed such a dir as its `--folder` must not write
  there: redirect writes (uploads, STOR, caches) to the temp scratch above. (Real
  bug seen: server-dummy's FTP `STOR` wrote uploads into its read `--folder` = the
  qnetworkreply source dir, so `tests/.../upload/qnetworkaccess-putToFtp-*` piled up
  and got `git add`ed. Fix was to route `/qtest/upload` to `QDir::tempPath()/
  server-dummy-ftp-<pid>`, removed on SIGTERM -- not a `.gitignore`.)
- A fixture the test only reads is found where it lies, with
  `QFINDTESTDATA("<name>")`; it needs no copy. `QFINDTESTDATA` tries, in order:
  the test binary's folder, the installed tests path, then the folder of the
  source file that calls it. Hence name the fixture relative to that `.cpp`: a
  fixture beside it is `"<fixture>.ini"`, and one in the parent of a `test/`
  subfolder is `"../<fixture>.ini"`. A copy beside the binary wins that search;
  hence a needless one hides the checked-in file once the two differ.
- A fixture the test or its helper changes -- e.g. a live config the server
  rewrites and the test edits between cases -- is copied, so that the checked-in
  file is never written: at run time into a `QTemporaryDir` (`QFile::copy()` of
  the `QFINDTESTDATA` path, or written there through the helper's editor), or,
  when it takes repeated changes across the run, beside the binary by the build
  (the `.pro` side lives in `lang/qmake.md`'s Testing section).
- If `git status`/`git diff` shows generated files under `tests/`, the writer is
  aimed at the wrong place -- **fix the writer**, do not paper over it with a
  `.gitignore` (that just hides the leak and still writes junk on every run), and
  never `git add` test output. `test-env.ini` is fine: it is `write_file`d at
  `$$OUT_PWD` (the build tree), not the source tree.

### Preserve a test's tested nature -- use the DOMAIN, not `localhost`/`127.0.0.1`

The tagged-release tests are the spec: an adaptation must change WHERE a test
reaches its server (a bundled loopback stand-in), never WHAT the test exercises.
When the upstream test connects by a host **name** (`QtNetworkSettings::serverName()`,
`https://<name>/...`), it is deliberately exercising name resolution and name-based
certificate validation. Do NOT degrade that to a raw `localhost`/`127.0.0.1` literal
to "make it connect" -- that silently drops the DNS + SAN-matching coverage the row
was written for. Only fall back to a literal when the true name genuinely can't pass
where the literal does, and say so in the deviations report.

The infrastructure that makes the name work on a rootless, loopback-only box:

- **`TestServer::domainName()` returns `qt-local-server.test`** -- the host adapted
  tests connect to. A distinct, `.test`-reserved name (RFC 6761, never resolves
  globally) so a `git diff` of "which rows we touched" is obvious. The legacy
  `QtNetworkSettings::serverName()` (`qt-test-server.qt-test-net`) still resolves too,
  for rows left on the upstream name.
- **server-dummy carries one multi-SAN self-signed cert** (`spdy_certs.h`, mirrored
  into the `qt-test-server-cacert.pem` a client trusts) covering `qt-local-server.test`
  + `qt-test-server.qt-test-net` + `localhost` + `127.0.0.1` + `::1`, so verification
  holds whichever form a client uses. Regenerating it is a one-off; keep it a SUPERSET
  so nothing that already trusts it breaks. NB `domainCert()` is compiled INTO each
  test binary, so after changing the cert you must rebuild the tests, not just
  server-dummy (else a hardcoded-cert row like `tst_QSslSocket::resume` compares stale).
- **A shared persistent DNS resolver** (`server-dummy dnsd`, on `TestServer::port(53)`)
  maps those names to loopback with no `/etc/hosts` or `resolv.conf` (both need root).
  `TestEnv::getServer()` calls `TestEnv::ensureResolver()`, which launches it **detached**
  once, points XD's `QHostInfo` at it via `$QT_HOSTINFO_NAMESERVER`, and refreshes a
  `dns/lastLaunch` keepalive in `test-env.ini`. The daemon self-terminates after ~10 min
  with no activity, and it refreshes that deadline on every query it ANSWERS (not only on
  `dns/lastLaunch` writes) -- so it survives a long single test binary that resolves the
  test host repeatedly, yet an idle box is still left clean, and a busy run pays ONE DNS
  launch not one per test. Resolver liveness is a **UDP** bind-probe (a TCP `canBind()`
  would miss a UDP listener).

### server-dummy behaves as the test case asks, not as it sees fit

server-dummy simulates server routes and their edge cases; each test case picks
the server's behavior for the edge case it targets.

- Give a behavior that only some servers show (an abort on a socket error, a
  delay, a pacing) an `.ini` switch whose default keeps the server as it was;
  hence the existing test cases stay as they are.
- Turn it on only in the rows whose edge case has it, through the
  `TestServerEditor`; better still, duplicate the test case, with one row for
  each side of the switch.
- The details live in `tests/auto/helpers/server-dummy/README.md`.

### A real external host → gate on `TestEnv::hasInternet()`

Prefer serving every fetch from server-dummy under a test domain (above), so the row
stays deterministic and runs offline. Only when a test's TESTED NATURE genuinely IS a
real external fetch -- exercising the system trust store, or pulling a canonical public
resource -- may it reach outside server-dummy / loopback / the injected test domain, and
then it MUST gate on `TestEnv::hasInternet()`, with these semantics:

- **Internet up but the host unreachable → let it FAIL.** A genuine failure while
  connectivity exists is a real regression; never mask it with a skip.
- **No internet → `QSKIP` (with a reason).** The row cannot run on an offline box; skip,
  do not fail.
- **`hasInternet()` probes with a RAW TCP connect to a well-known public IP** (for example
  `1.1.1.1:443`) on a short timeout -- NOT via `QHostInfo`. The suite points
  `$QT_HOSTINFO_NAMESERVER` at server-dummy's `dnsd`, which knows only the test hosts and
  answers NXDOMAIN for public names, so any resolve-based check would wrongly report "no
  internet". Make it a reusable `TestEnv` helper.
- Where the host redirects http→https, use **HTTPS** (that adds only a TLS layer; the
  GET / status / size / content assertions are unchanged) and pick a stable canonical host
  (e.g. `rfc-editor.org` for an RFC, not a mirror that 301-redirects).
- This does NOT cover **negative** tests that EXPECT an unknown/unreachable host
  (`HostNotFoundError`, `ProxyNotFoundError`): those must run offline and stay ungated. Nor
  host STRINGS only PARSED (cookie, URL, or proxy-selection data) and never connected to --
  those are plain data, not network reach.

### Build only through `build.sh`; scope ONLY with `--filter`

NEVER hand-roll the compile -- no direct `qmake ... CONFIG+=memory_safe`, no
`cd`-into-a-subdir-and-`make`. Every build you run goes through the repo's own
`./build.sh`, and the ONLY knob you use to narrow it is `--filter`:

    ./build.sh --memory-safe --filter '<path-regexp>'

- `--memory-safe` (bare) selects the Fil-C toolchain -- it forwards
  `CONFIG+=memory_safe`, swaps the mkspec to the clang family, and installs Fil-C
  if absent. Do not also spell the spec, the compiler, or `CONFIG+=memory_safe`
  yourself; that is exactly what `build.sh` exists to get right.
- `--filter <regexp>` (alias `--only`) builds ONLY the projects whose path
  relative to the repo root matches the extended regexp, one at a time and in
  build order -- one test is `--filter 'tests/auto/network/access/qsslsocket/'`,
  a set is an alternation `--filter 'qsslsocket|qhttpnetworkconnection'`. Scope
  a one-at-a-time Fil-C run this way and no other; a broken unrelated `.pro`
  cannot block the subset you asked for.
- `--filter` is only the base filter over the build, nothing more: it does
  NOT run qmake for each match, and it does NOT limit the build to recorded
  projects. The build walks the `.qmake.save_space` cache in its order, then
  goes on with every other `.pro` the filter matches (tests, examples, a
  subdirs `.pro`), in `find | sort` order. qmake runs for a match only when
  none ran for it yet; the first `--filter` build of a build dir runs qmake
  once for the entire project, which also records the build order. To run
  qmake again, pass `--qmake` alongside `--filter`: qmake then runs for the
  entire project, and the filter picks from that result.
- The build order is dependency order because the recording runs a plain
  `qmake` (no `-r`) and then `make qmake_all`, which reaches each subdir the
  way a build does. A recursive `qmake -r` reads `SUBDIRS` in listed order,
  NOT dependency order (see `lang/qmake.md`), so never rely on it for order.
- The cache keeps its records across runs, and no run writes a line twice.
  `--qmake`/`--refresh` never drop a record; only `--rebuild[=<regexp>]`
  (empties a finished time) and `--clean` (drops finished lines) do, and only
  for the projects that `--filter` (base filter) and then `--rebuild`
  (sub-filter, on top of the base filter) name. A bare `--clean` resets the
  whole cache. A record's staleness is the user's call: they pass `--rebuild`.
- Each build variant (debug, release) gets its own finished line, written
  at post-link, so building one variant never blocks or skips the other.
- `--qmake` stops at the first project whose qmake fails. Only
  `--force-qmake` (`--qmake` plus make's keep-going `-k`) goes on past it;
  never add `-k` to a default path.
- `--save-space` reclaims disk once each project links: it deletes every
  object file (`*.o`, or `*.obj` on Windows) in the project's objects folder
  and in its build folder, plus the moc, rcc and uic output; the target and
  its import library stay. Hence keep no file of your own with those suffixes
  in a build folder: a `--save-space` build deletes it.
- XD's `lib/` and `bin/` are shared outputs: a library or tool build writes
  there even from another build dir. Check which toolchain built what is
  there (`readelf -d lib/libQt5Core.so` naming `libpizlo` means Fil-C) before
  building a library, and match it with `--memory-safe`; a scratch
  `BUILD_DIR` only isolates the Makefiles, objects, and test binaries. Even a
  qmake-only run from a scratch `BUILD_DIR` rewrites the library metadata in
  `lib/` (`*.prl`, `*.la`, `*.pc`, whose `QMAKE_PRL_BUILD_DIR` then names the
  scratch dir); restore it afterwards with a `--qmake --no-build` run in the
  real build dir, using the same toolchain flags it was made with.
- Trust `build.sh`'s mode flags: `--debug` always builds debug, `--release`
  release, and `--release-debug` release with debug info, XD's own tree
  included (each qmake call then gets the single-variant values of "Build debug
  first" below, and a project whose Makefile was made for the other variant is
  cleaned and made again). Do not check the Makefiles, the defines, or a
  test's `Config:` line to confirm it, and do not add such a check to a
  script. Without a flag, XD's tree builds the variants its configuration
  names, which on Linux is release only (since both variants would get the
  same library file name there). Hence always pass `--debug` (or `--release`
  when the user asks for release), for every XD build, Fil-C or not: its
  binaries then carry `-g` and check `Q_ASSERT`, and Fil-C panics symbolize
  (see `lang/fil-c.md`). A hand-rolled `qmake ... -O2` build silently drops
  `-g`, hence its panic frames print as `<somewhere>` and cannot be
  classified, another reason the raw-qmake path is banned. Run the resulting
  binary per `fil-c.md` (`LD_LIBRARY_PATH=<fil-c lib> ./tst_foo
  -nocrashhandler`).

### Build filters

Reusable `--filter` regexps, one per subsystem, so a run scopes to exactly the
`.pro`s a change touches. OpenSSL is deliberately absent from every filter:
making its shared libs link the Fil-C runtime (`libc.so.6666` + `libpizlo.so`)
rather than native `libc.so.6` is `build.sh` / `tools/build-handler.sh`'s job,
NOT the filter's. A bare `--filter` over the openssl `.pro`s
(`libeay32`/`ssleay32`) compiles Fil-C objects but links a NATIVE `.so` the
Fil-C process cannot load (`QSslSocket: cannot call unresolved function ...`,
"Using SSL library (0)") -- so never rebuild openssl to fix a Qt-side change;
leave it to `build.sh`.

- **Network** -- QtNetwork + the bundled server-dummy + the network test being
  run (qsslsocket, qhttpnetworkconnection, ...). No openssl:

      --filter 'src/network/network.pro|helpers/server-dummy/server-dummy.pro|ssl/qsslsocket/qsslsocket.pro'

  Swap/extend the trailing test alternative for the case at hand, e.g.
  `...server-dummy.pro|ssl/qsslsocket/|access/qhttpnetworkconnection/'`.

### Build debug first; do release only after debug is green

The Qt config here is `debug_and_release`, so a plain build compiles every
source twice, once debug and once release. While iterating or testing, build
debug ONLY, and move to release only once the debug build has finished
successfully. This halves the compile time of each iteration and surfaces
errors one config at a time.

- Force a debug-only build with plain command-line `CONFIG` values that
  include XD's `no_debug_and_release` flag:

      qmake <spec> <project> CONFIG+=no_debug_and_release \
          CONFIG-=debug_and_release CONFIG-=build_all CONFIG-=release CONFIG+=debug

  The flag is what makes it stick: on win32 and mac, `qt_module.prf` (and
  `qt_helper_lib.prf`, `qt_plugin.prf`, `qml_plugin.prf`) add
  `debug_and_release` back while the `.pro` is read, unless the flag is set.
  It yields a single-config debug Makefile (no `release-all` target). Do not
  pass these values after qmake's `-after`: a Qt module then names itself
  while the dual config is still set (`Qt5Core.dll`, no `d`), but links its
  dependencies after it is gone (`libQt5Cored.a`), so a build links stale
  libraries or fails with undefined symbols.
- Only a debug build checks `Q_ASSERT` (and `Q_ASSERT_X`): release defines
  `QT_NO_DEBUG`, which compiles every assert away. A test run against a
  release library therefore proves nothing about an assert, so verify a new
  or changed assert on a debug build (the single-config form above), and say which
  config ran when reporting. The test's `Config:` line names the config of
  the QtCore it loaded ("release build" or "debug build").
- In XD's own build, `build.sh --debug` passes these values for you (see
  "Build only through `build.sh`"). When a full debug rebuild is too costly,
  recompile only the files holding the asserts with them forced on, without
  touching the Makefile, then the same way back:

      touch <files>; make DEFINES="$(sed -n 's/^DEFINES *= //p' Makefile) -DQT_FORCE_ASSERTS"
      touch <files>; make
- Once the debug build passes, build and check release the same way, with
  `CONFIG+=no_debug_and_release CONFIG-=debug_and_release CONFIG-=build_all
  CONFIG-=debug CONFIG+=release`, or the normal dual build.
- Exception: when the user explicitly tells you to fix, build, or check the
  release config first, or release only, do that instead. Their instruction
  wins over this debug-first default.

### Prevent recompile — freeze the edited header's mtime, bump what must rebuild

Whenever you edit a `.h` file, set the modify date to `2000/1/1` so that it does
not cause recompile where we don't want; then manually change the modify date of
the files that we want to recompile (set their modify date to "now + 1 second").

Why this matters: make/qmake rebuild every object whose header prerequisite is
newer than the object, so touching a widely-included header — worst of all one
baked into the precompiled header, like `qglobal.h` — drags the WHOLE module
(hundreds of `.cpp`, minutes-to-hours under a slow toolchain like Fil-C) through
a full recompile for a change only a handful of translation units actually need.
Freezing the edited header's timestamp hides the edit from make's newer-than
check; then you hand-pick exactly the sources that must see the change and bump
only those, so the link picks up just the objects that really changed.

    touch -d 2000-01-01 path/to/edited.h        # hide the header from make
    touch -d "$(date -d 'now +1 second')" a.cpp b.cpp   # rebuild only these

On Windows, where `touch -d` is not available, call
`~/AGENT-tools/tools/save-as-old.cmd path\to\edited.h` for the freeze step (it
sets the header's modify date back to `2000/1/1`), then
`~/AGENT-tools/tools/save-as-new.cmd a.cpp b.cpp` to bump the picked sources (it
sets them to now + 1 second, so they land newer than their objects).

The picked sources still `#include` the edited header, so they compile against
the new contents. Use this only when you KNOW which TUs need the change; when a
header change must reach everything, let the normal full rebuild run.

A header that a module's precompiled header includes (any QtCore header, in
every module's `.pch`) cannot be hidden this way: clang checks the header's size
as well, and refuses the stale `.pch` ("has been modified since the precompiled
header was built"). After such an edit, delete the `.pch` folder of each module
in the build dir; hence each module builds its precompiled header again, and
recompiles in full.

### Expected-fail, guarded — never add BLACKLIST files

Do not add (or extend) a `BLACKLIST` file to paper over a test that fails in the
current environment. A blacklist is an unconditional, out-of-band veto: it hides
the failure EVERYWHERE, so a genuine regression on a capable machine still reads
as "blacklisted" and passes unnoticed. If you find a `BLACKLIST` file that was
added to hide an environmental failure, undo it.

The only sanctioned way to keep a known-environmental failure green is an
in-source **expected-fail**, and only when it is **guarded by a runtime
precondition check** — so the mark applies solely where the precondition is
genuinely missing, and the test still runs (and can still catch regressions)
everywhere the precondition is present:

    // right before the assertion that fails without the precondition:
    if (!<precondition is available>)
        QEXPECT_FAIL("", "<why it cannot pass here>", Abort);
    QVERIFY(<the thing that needs the precondition>);

The guard must test the ACTUAL precondition at runtime — not a blanket
compile-time platform macro. For example, an OpenGL test checks whether GL is
actually usable (create a `QOpenGLContext` and see if it succeeds, or query the
platform's OpenGL capability) and expects failure only when it is not; a bare
`#if defined(Q_OS_LINUX)` would wrongly expect failure on EVERY Linux, including
ones with a working GPU, and turn the real pass into an XPASS. When the true
precondition is subtle (e.g. "broadcast datagrams loop back here"), probe it
directly — send one and see — rather than guessing from an interface flag.

- A test that cannot even RUN without the precondition (it would crash, not just
  mis-compare) uses a guarded `QSKIP` instead of `QEXPECT_FAIL` — same rule,
  guard it by the real precondition check.
- `QT_PTR_TRACKING` (the Fil-C build) is a legitimate guard for a failure that is
  specific to Fil-C's pointer model — e.g. `#ifdef QT_PTR_TRACKING QSKIP(...)`
  for code whose native-pointer interop Fil-C cannot follow.
- Never reach for a `BLACKLIST` file as the shortcut. Convert any you find (or
  are tempted to add) into a guarded expected-fail, or a guarded skip.

## Keep `qMove` and the `std::move` it wraps; never strip it as "redundant"

`qMove(x)` is not just a shorter spelling of `std::move(x)`, and an
explicit move is not noise that a modern compiler makes unnecessary. On
some supported compilers the move only happens because the code asks for
it by name. Removing a `qMove` (or the `std::move` under it) can silently
turn a move back into a deep copy, or stop the move from happening at all.

The macro expands three ways, which is the whole point of using it instead
of a bare `std::move`:

- To `std::move(x)` where the compiler advertises C++11 rvalue references
  (`Q_COMPILER_RVALUE_REFS`).
- To plain `(x)` on anything older, so the same source line still compiles
  on a pre-C++11 toolchain instead of failing on an unknown `std::move`.
- On MSVC that C++11 gate is `_MSC_VER >= 1600`, which is MSVC 2010 (VC10)
  and up, so from MSVC 2010 onward `qMove(x)` really is `std::move(x)`.

Example, and the main reason the explicit form stays: on MSVC 2010 a move
only happens on its own when the optimizer runs, that is, in a **release**
build. When a function does `return localObject;`, a release build applies
the named-return optimization (or move-constructs the result), but a
**debug** build does neither: with the optimizer off there is no such
optimization and no implicit move, so the return copy-constructs. For a
heavy type (a string, an image, a container) that is a full deep copy on
every call. Writing `return qMove(localObject);` hands the return an
rvalue, so it move-constructs in **every** build, debug and release alike.
In short: MSVC 2010 never does the move unless it is a release build,
unless we explicitly use `qMove`.

The same "never implicit" point holds for moving out of any named lvalue,
a local you still name, a data member, a by-value parameter you store:
the language keeps that value alive, so `member = qMove(this->field);`
moves only because it says so. Drop the `qMove` and it copies.

- Do not remove, unwrap, or "simplify away" a `qMove` and/or `std::move`
  on the grounds that the compiler would move anyway. On the older
  supported compilers it may not.
- When you add code that returns a heavy named local, or assigns from an
  lvalue the code is finished with, prefer `qMove(...)` so the move is
  guaranteed across the whole compiler matrix, not just on the newest one.
- The reverse also holds: do not paper a real problem over by sprinkling
  `qMove` where a plain copy is what the logic needs. Use it where a move
  is correct and wanted, which is the usual return-a-local and
  assign-from-a-spent-lvalue case above.

## Copy-initialize a local from a call, don't direct-init: `T v = qMove(expr);`

Prefer `T v = qMove(expr);` over the direct-initialization form `T v(expr);`
when `expr` is a function/constructor call whose result initializes a local.
Two reasons, both MSVC-2010-driven:

- **Most-vexing-parse safety.** `T v(expr);` can be read by the compiler as a
  *declaration* rather than an object construction (MSVC 2010 is especially prone
  to treating `T v(Arg());`-shaped lines as a function declaration returning `T`).
  The copy-initialization form `T v = ...;` is never ambiguous — it is always an
  object initialization. Example, from the test helpers:
  `QUrl url = qMove(httpServer->url("/qtest/rfc3252.txt"));`
  not `QUrl url(httpServer->url("/qtest/rfc3252.txt"));`.
- **Guaranteed move, not copy.** Wrapping the initializer in `qMove` makes the
  local move-construct from the (already temporary) result on *every* build
  including an MSVC 2010 debug build, per the `qMove` rule above — never a deep
  copy. (`= expr` without `qMove` may still copy in a debug build on the older
  toolchains.)

This applies to a local initialized from a call; a member initialized in a ctor
init-list, or a local initialized from a plain literal/braced value, is unaffected.

## Initialize data members in the constructor, never in-class (MSVC 2010)

MSVC 2010 does not support C++11 in-class (default member) initializers — a
value written on the member's own declaration inside the class or struct body,
like `quint32 m_tableSize = 0;` or `FrameType type = FrameData;`. Every
non-static data member must instead be initialized in a constructor's member
initializer list. So:

- Never write the `= <value>` on a data member's declaration. Move that value
  into the constructor's init list: declare `quint32 m_tableSize;` and add
  `, m_tableSize(0)` to the constructor.
- When a struct or class had NO constructor and relied only on in-class
  initializers, ADD an explicit (usually `inline`) default constructor whose
  init list sets every member, and drop all the in-class initializers.

Wrong, in-class initializers MSVC 2010 rejects:

    struct Frame {
        FrameType type = FrameData;
        quint8 flags = FlagNone;
        quint32 streamID = 0;
    };

Right, an explicit constructor initializes them:

    struct Frame {
        inline Frame() : type(FrameData), flags(FlagNone), streamID(0) {}
        FrameType type;
        quint8 flags;
        quint32 streamID;
    };

When you touch a class or struct that breaks this (whether from this run or an
earlier one), fix it in the same change.

## Prefer `Q_GLOBAL_STATIC` over a function-local or file-scope static

For a translation-unit or global object with static storage -- a cache, a
registry, a lazily-built table -- use `Q_GLOBAL_STATIC(Type, name)`. Do NOT
hand-roll a function-local static (`static T &get() { static T t; return t; }`),
and do NOT use a bare file-scope `static T t;`.

Use `Q_GLOBAL_STATIC` for a lazily allocated object even when a function-local
static pointer would keep it alive until process exit. Handle access during
shutdown through the global's lifetime and destruction checks instead of
replacing it with a leaked function-local allocation.

    Q_GLOBAL_STATIC(QVector<QSharedPointer<Foo> >, fooRegistry)
    // On XD, the accessor returns a QRef:
    fooRegistry()->append(x);
    QRef<QVector<QSharedPointer<Foo> > > registry = fooRegistry();
    const QVector<QSharedPointer<Foo> > snapshot = *registry;

Why:

- Thread-safe construction on every compiler. A C++11 "magic" function-local
  static locks its own first-time init -- but MSVC 2010 (a target this file
  cares about) does NOT implement that, so two threads racing the first call can
  double-construct or read a half-built object. `Q_GLOBAL_STATIC` does the
  locking itself.
- Safe teardown. It destroys the object at exit and then reports itself gone
  (`name.exists()` is false / `name.isDestroyed()` is true, and the accessor
  returns null), so late access during shutdown is detectable instead of
  touching a destroyed object -- the static-destruction-order fiasco a bare
  file-static invites.
- It is the established Qt idiom, so the code reads as first-party Qt.

What the accessor (`name()`, `name->`) returns depends on the Qt in use:

- On XD, a `QRef` (a strong reference): it keeps the object alive while held,
  even past the global's destruction at exit. Code that stores the result
  keeps it as `QRef<Type > x = name();`, not as a raw pointer, and passes
  `x.data()` where a `Type *` is needed. Code that targets a version before
  5.6.6 (see `QT_VERSION_TARGET`) gets a `QPtr` instead, which also converts
  to a raw pointer by itself.
- On non-XD Qt, a raw `Type *`.

Either way, use `name()->member(...)` (or `*name()`). The result is non-null
throughout normal run time and only turns null at shutdown (on XD once the
destruction begins, on non-XD Qt once it has completed); guard with
`name.exists()` / `name.isDestroyed()` ONLY where access at shutdown is
genuinely possible.

## Referencing a Qt module library — never open-code OR look up its name

In a `.pro`/`.pri`/`.prf`, never build a Qt module's library NAME to feed a
raw `-l`. Every one of these is wrong:

- `-lQt5Core...` — bakes in the major version `5`.
- `-lQt$${QT_MAJOR_VERSION}Core...` — still open-codes the `Qt` prefix and the
  `Core` suffix; the whole `Qt<version><Name>` spelling is Qt's to define, not
  ours to reconstruct (it changes across Qt 5 -> 6 and on).
- `-l$$QT.core.module...` (and `-l$$qtLibraryTarget($$QT.core.module)`) — reads
  the consumer-facing module metadata, which is NOT reliable in a build-internal
  `.pri`: a `qt_static` build changes that variable's name, and it does not even
  exist yet when only the static Qt has been built — exactly the point where
  these files run. It can resolve to empty and silently emit a broken `-l`.

Do it name-free instead:

- Prefer `QT += <module>` whenever link ORDER does not matter — qmake pulls the
  library the right way and no name is ever written.
- For a genuine order hack (a static archive that must be re-scanned because a
  later archive holds symbols it needs — e.g. freetype's `ftgzip` needs the zlib
  compiled into QtCore, and `QtZlib` is a `header_module` with no lib of its own
  to name), prefer a linker GROUP over naming the provider:
  `-Wl,--start-group ... -Wl,--end-group` on GNU-style linkers (gcc/clang/MinGW
  ld), gated off MSVC (whose linker resolves regardless of order). A group makes
  ld re-scan the archives, so nothing has to name QtCore at all.

When you genuinely must name the lib for a raw `-l` (no group possible), use
`qtModuleLib`, which turns a `QT +=` keyword into its `-l` lib name:

    LIBS += -l$$qtModuleLib(core)     # -> -lQt5Core / -lQt5Cored

It takes the same keywords as `QT +=` (`core`, `gui`, `widgets`, `testlib`,
`core-private`, ...; `testlib` correctly yields `Qt5Test`). Internally it
resolves the module id (so `qt_static` is handled), reads the stable unversioned
`QT.<id>.name`, and runs it through `qt5LibraryTarget` — so no hardcoded version,
the debug/platform + framework suffix is added, and it never touches
`QT.<name>.module`. If that module's `.pri` never loaded, it warns once and falls
back to constructing the name itself. It lives in
`mkspecs/features/qt_functions.prf` next to `qtModuleIdFromKey`;
`src/3rdparty/freetype_dependency.pri` uses it.

Do NOT hand-assemble the lower-level pieces when `qtModuleLib` fits:

- `qtLibraryTarget($$1)` only appends the suffix to the base you pass —
  `qtLibraryTarget(core)` is `-lcore...`, wrong, NO module→lib mapping.
- `qt5LibraryTarget(QtCore)` is what `qtModuleLib` calls under the hood; reach
  for it directly only when you already hold the unversioned `Qt<Name>`.
- `qtModuleIdFromKey(core)` returns the module KEY (`core`/`core_static`), NOT a
  lib name.

Related: XD's `xd_functions.prf` `xd_module(name)` returns a FILE name
(`Qt5Core.dll`, with extension) for file references, not an `-l` base — don't
reach for it here. The comment-side twin (name the module `QtCore`, not
`Qt5Core`, in prose) lives in `../comment.md`.

## qmake: function-local variables, and `break()` in loops

- Variables assigned inside a `defineReplace` or `defineTest` are LOCAL to that
  call — they do NOT change the caller's or any global variable unless you
  explicitly `export(var)`. So do NOT defensively prefix a function's locals
  with a unique tag (`qtml_`, `mymod_`, ...) to "avoid clobbering the caller":
  plain names (`name`, `id`, `letter`) are safe. (A function still READS the
  outer value of a name, so assign it fresh before use when you don't want an
  inherited value; `unset(var)` clears an inherited one.)
- `break()` is valid to leave a `for(...)` loop early, including the infinite
  `for(ever) { ... break() }` form. There is NO `forever { }` loop in qmake —
  `break()` inside a bare `forever { }` errors with "Unexpected break()"; write
  `for(ever)` instead.

## A feature that must run before another is loaded from that other one

When a feature `<early>.prf` sets what another feature `<late>.prf` reads (a
variable, such as the `QT` that `qt.prf` resolves), `<late>.prf` loads it, on
its first line that reads it, guarded by `<early>`'s own `CONFIG` value:

    <early>: load(<early>)

- qmake loads the features of `CONFIG` from its last value to its first, and
  skips a feature already loaded; hence the line loads `<early>` only when
  nothing loaded it yet, and a project may still load any other feature
  before it.
- Never reorder `CONFIG` to get the order (such as moving `<early>` to the end
  in `default_post.prf`): that takes the order out of the project's hands.
- A project opts out with `CONFIG -= <early>`, which the guard honors.

## A QObject subclass wired into signals/slots needs `Q_OBJECT`

Any `QObject` subclass you define that takes part in signal/slot wiring must carry
the `Q_OBJECT` macro, so moc generates its own meta-object. This includes a class
that declares its own signals or slots, that is used as a signal SOURCE, whose
methods are named in string-based `SIGNAL()`/`SLOT()` connects, or that Qt must
introspect at run time (`sender()`, `qobject_cast`, queued-connection delivery of
its signals, dynamic properties).

The trap is that a NEW-STYLE pointer-to-member `connect()` to a plain method
happens to compile and run WITHOUT `Q_OBJECT` -- `connect(src, &Src::sig, obj,
&Obj::onSig)` links because the member is an ordinary function pointer, not a
moc-resolved slot. So the missing macro goes unnoticed: the class builds and that
one connection fires, right up until someone adds a signal, a `SLOT("...")`
string, a `sender()` call, or a queued connection -- then it silently misbehaves
(a declared signal resolves against the BASE `QObject`'s meta-object, `sender()`
returns wrong/null, the string-based connect fails at run time with a
`No such slot` warning).

- So whenever you add a `QObject` subclass that is connected to or from ANYTHING,
  give it `Q_OBJECT` from the start -- do not rely on the new-style-connect
  loophole. A fixture helper that only needs to observe a signal is often better
  as a plain (non-`QObject`) object with a lambda slot, or folded into an existing
  `Q_OBJECT` class, rather than a new macro-less `QObject`.
- Adding `Q_OBJECT` means the class must be moc'd: a class defined in a `.cpp`
  needs that `.cpp` to `#include "<name>.moc"`, and after adding either the macro
  or the include you must RE-RUN qmake so the Makefile picks up the new moc build
  (see the next section) -- an incremental `make` alone leaves it unbuilt and you
  get `undefined reference to vtable`/`staticMetaObject` link errors.

## The `super` typedef comes right after `Q_OBJECT`

A class with `Q_OBJECT` (or `Q_GADGET`) declares its `typedef <Base> super;`
(see "Reach a base class's members through `this->` or `super::`" in
`lang/cpp.md`) on the line right after that macro, before any `friend`
declaration: the macro must open the class body, and the typedef then leads
everything after it.

    class Widget : public QObject
    {
        Q_OBJECT
        typedef QObject super;
        friend class WidgetPrivate;
    public:

## Including a generated `moc_*.cpp` / `*.moc`, and re-running qmake after

moc turns each `Q_OBJECT` header into a `moc_<header>.cpp`, which qmake by default
compiles as its OWN object (a separate entry in the Makefile). Two cases pull it
into a hand-written `.cpp` instead:

- A `Q_OBJECT` class defined INSIDE a `.cpp` (no header of its own): its moc
  output is `<name>.moc`, and that `.cpp` MUST `#include "<name>.moc"` — there is
  no header for qmake to moc separately.
- A `.cpp` whose moc code must reach symbols PRIVATE to that `.cpp` — file-static
  helpers, `.cpp`-local types the generated calls touch — can end with
  `#include "moc_<header>.cpp"`. Compiled standalone, `moc_<header>.cpp` only
  `#include`s the public header and cannot see those `.cpp`-private symbols;
  including it into the `.cpp` gives it that visibility. Do this ONLY when the moc
  genuinely needs `.cpp`-private access; a public class whose moc needs nothing
  private (most of them, e.g. QIODevice) leaves the include OUT and lets qmake
  compile the moc separately.

When a source `#include`s its moc (either form), qmake DETECTS the include and
does NOT also inject that moc file as a separate object — so there is exactly one
definition. That detection happens at qmake time: if you ADD or REMOVE such an
include and then only run an incremental `make`, the Makefile is stale (the moc
is still, or no longer, compiled separately) and you get `multiple definition`
(double-compiled) or `undefined reference` (not compiled) link errors for the moc
symbols. The fix is to RE-RUN qmake so the Makefile is regenerated from the
current includes, then build — never treat such a link error as a code bug before
re-running qmake.

## Name a `build-handler.sh` variant function shared part first, variant last

When a `bh_` function in `tools/build-handler.sh` is a variant of another one
(the same action in another mode or for another kind), its name starts with the
whole name of the function it varies and ends with the variant word:
`bh_<subject>_<action>_<variant>`. The shared part is what a reader searches
and sorts by; hence each variant lists right next to the function it varies.

- `bh_<framework>_build` and its static twin `bh_<framework>_build_static`,
  never `bh_static_<framework>_build`.
- The same for any other pair, such as `bh_<dependency>_build` and
  `bh_<dependency>_build_static`, or `bh_<step>_run` and `bh_<step>_run_held`.
- A function whose subject is the variant's own feature keeps that word in
  front: `bh_<feature>_record` records the `<feature>` list, and is no variant
  of some `bh_record`.

## Keep `build-handler.sh`'s comments short; its docs live in `build-handler.md`

Every run sources `tools/build-handler.sh`, and so does every sub-shell build
it starts (a dependency's own `build.sh`); hence the script keeps its comments
short, and what a reader needs lives in `tools/build-handler.md`.

- A helper function's description goes into the md, under a section for its
  kind of helper (such as "Clean helpers"); the function keeps only an
  `# Args: <args>` line, and none when it takes no argument.
- A list that grows with the features (the flags, the hook stages, the
  variables a run passes on) lives in the md alone; the code points there with
  one line, such as `# build-handler.md lists the flags.`.
- A comment inside a function body that explains how its logic works stays
  where it is (see `comment.md`, "Removing the comments of a symbol removes its
  doc-comment only").
- Change the md in the same change as the code it describes.

## Never edit a `.prf`, `.pri`, `.conf` or build script while that tree builds

Every Makefile qmake writes lists, as its own prerequisites, the `.pro` and
every `.pri`, `.prf` and `qmake.conf` it loaded. So when one of those files
changes while a build of that tree is still running, `make` re-runs qmake for
each project it reaches afterwards, and those projects are generated from the
half-edited file. The projects built before the edit and the ones built after
it then disagree, in silence.

- Wait for the build to finish (or stop it) before touching any file under
  `mkspecs/`, any `.pri`, or a `.pro`. Test the edit with a fresh run.
- The same holds for a shell script the build sourced, like
  `tools/build-handler.sh`: the running shell keeps reading it from disk. When
  an edit cannot wait, write the new content to a temporary file and rename it
  over the old one, so the running shell keeps its old copy (a new inode) and
  only the next run sees the change.

## The `bin/qmake` binaries are gitignored per-host bootstrap artifacts

`bin/qmake` itself is a tracked dispatch shell script: by `uname -s` it forwards
to the host's real qmake -- `qmake-macos` (Mach-O), `qmake.exe` (PE), or
`qmake-linux` (ELF). Only that script and `bin/qmake.exe` are committed:
`.gitignore`'s `bin/qmake*` rule (with just `!bin/qmake` and `!bin/qmake.exe`
negated) leaves `bin/qmake-linux` and `bin/qmake-macos` GITIGNORED, living in NO
commit -- not even the GCC/Linux commit, whose `bin/` tree holds only those two
tracked files. Confirm with `git check-ignore bin/qmake-linux` and
`git ls-tree <gcc-commit> bin/`.

They are built per host, on demand: when the dispatched binary is missing,
`bin/qmake` bootstraps it by running `qmake/build.sh`, which emits the
host-suffixed name via its `BIN_SUFFIX` (`-linux` / `-macos`, or `.exe`), so
each machine grows its own and a stale one simply regenerates.

### Rebuilding after a change to qmake's own source

A fix under `qmake/` (e.g. a generator in `qmake/generators/`) does not reach
the running qmake until its binary is rebuilt. Do it with:

    rm -f bin/qmake-linux           # drop the stale one
    bin/qmake -v                    # the dispatch script re-bootstraps it
    # or, to watch the build directly:
    BH_HEADLESS=1 bash qmake/build.sh --release

The bootstrap compiles ALL of qmake (every generator, `mingw_make.cpp`
included), so a clean build also proves the fix compiles. qmake is built WITHOUT
Fil-C -- a plain native gcc build, NEVER `--memory-safe=filc`: qmake is a build
TOOL that must run natively, and a Fil-C qmake would need `libpizlo.so` and be
huge and slow. The `--release` bootstrap emits an unstripped binary.

### Never commit or amend the host binary

Because `bin/qmake-linux` and `-macos` are gitignored by design, do NOT `git add
-f` or amend them into any commit (the GCC commit included) -- that fights the
`.gitignore` and bootstrap model. Rebuilding is a purely local act with no
history impact: leave the binary untracked and let the bootstrap own it.
