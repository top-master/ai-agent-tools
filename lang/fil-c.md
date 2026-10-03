# Fil-C / memory-safe guard rules

Rules for the `#if` / `#else` splits that hand a memory-safe compiler
(Fil-C, reached through `__FILC__`, `QT_PTR_TAGGING`, `QT_PTR_TRICKS`, and
the like) a variant of code the normal build writes with a pointer trick.
The shared rule base redirects here whenever a turn writes or edits such a
guard. It also collects the runtime gotchas of Fil-C-built binaries -- see
"Running QtTest binaries under Fil-C" below.

## A slow or hung Fil-C run is a bug to sample, not "Fil-C overhead"

Never pin a slow path, a stall, or a watchdog timeout on Fil-C. Fil-C is C++
with Java-style memory-safety checks compiled in, but it is STILL compiled C++:
it runs at C++ speed, not JVM/interpreter speed, and a Fil-C binary connects and
computes in the same millisecond ballpark as a native one (the bundled
`server-dummy`, itself a Fil-C build, answers a connection in ~2 ms). The real,
EXPECTED price of Fil-C is SPACE -- larger binaries and higher RSS -- NOT
wall-clock time. So when something takes seconds it should not, or hangs until a
watchdog fires, the cause is program logic (a missed socket notification, an
un-woken `select()`, a never-released lock), and the way to find it is to SAMPLE
the live process and read the stuck stack -- not to hand-wave at the toolchain
or the box being "loaded".

Sample first, conclude second: see `~/AGENT-tools/tools/sampling.md` for the how
(gdb wall-clock sampling under `ptrace_scope=1`, demangling Fil-C's
`pizlonated*` symbols, and skipping the `filc_native_*` / `zsys_*` /
`libc.so.6666` runtime frames to reach the real Qt/app stack).

## Keep the variable's name across the guard

When the memory-safe `#else` branch stores the same value the normal branch
does, it MUST reuse that branch's variable name -- never invent a new name
for it. A tagged pointer packs a pointer plus a bit or two into one word;
the memory-safe branch splits them apart, but the POINTER is still the same
thing and keeps the same name. Only the value that had no name of its own
before -- the bit that lived in the spare low bits -- earns a fresh name.

- The packed word keeps its name. If the normal branch is `quintptr val`,
  the memory-safe branch is `QMutex *val` -- still `val`, only retyped --
  not `m_mutex`, `m_lock`, `m_memory`, or any other rename. Likewise a
  `quintptr q_val` stays `q_val`, and a packed parent pointer stays `p`.
- Only the extracted bit takes a new name (`bool m_locked`, a red/black
  colour `quint8 m_color : 1`, and so on), because it had none before.
- Do NOT add a helper method or field the normal branch never had just to
  bridge the two forms. Where both branches need the same derived value,
  build it from an accessor that already exists in both -- for instance the
  owner-list token is `reinterpret_cast<quintptr>(memory())`, not a
  new `lockToken()`.
- Factor the shared part out of the guard. When the memory-safe branch only
  ADDS to what the normal branch does, write the common line once and guard
  only the extra:

      val = 0;
      #if !QT_PTR_TAGGING
      m_locked = false;
      #endif

Why: someone comparing the two branches should see the SAME names doing the
same job, the memory-safe branch differing only where it truly must.
Renaming the shared value makes the branches read like unrelated code and
hides that they are one logic; a bridging helper such as `lockToken()` is
junk that exists only to paper over the rename.

## Building Fil-C from sources

Rebuilding to test a change does NOT mean rebuilding the whole toolchain.
Fil-C is three separable layers, each with its own build step and all
installing into `pizfix/`:

- the compiler -- LLVM/Clang with the FilPizlonator pass, built into
  `build/` (`build_clang.sh`, driven by `configure_llvm.sh`);
- the runtime -- libpas / `libpizlo.so` (`build_runtime.sh`);
- the two libcs -- yolomusl (bottom) and usermusl (top, the headers and
  `libc.so` user code compiles against) (`build_usermusl.sh` etc.).

Rebuild ONLY the layer you touched. A change confined to the runtime
(`libpas/src/libpas/*.c`) or to the user libc / its headers
(`projects/usermusl/**`) needs just `./build_runtime.sh` and/or
`./build_usermusl.sh` -- NOT a clang rebuild. The heavy LLVM/Clang build
(RelWithDebInfo + assertions -- many GB of disk, several GB of RAM to
link, hours single-core) is required only when the compiler pass
(`llvm/lib/Transforms/Instrumentation/FilPizlonator.cpp`) or LLVM itself
changes. So "run these small tests" almost never implies "rebuild Fil-C":
if a matching `build/bin/clang` already exists, running the tests is just
a compile-and-run, and a runtime/libc change is one of the two fast
scripts. Reuse an existing `build/` rather than recompiling clang.

**Never rebuild LLVM/Clang to build or test a libc or runtime change --
forbidden.** The full path (`build_base.sh`, and the `build_all*.sh` that call
it) reconfigures and recompiles LLVM+Clang from scratch (`configure_llvm.sh` ->
`build_clang.sh`) -- many GB of disk, hours single-core -- and its first act is
`rm -rf pizfix` (build_base.sh:30), destroying the working install. It is the
WRONG tool for a libc or runtime change, because the fork clang is
libc-agnostic: the SAME `build/bin/clang` compiles both the musl and the glibc
slice, and only the libc + runtime layers differ between them. The one genuine
reason to rebuild LLVM is a change to the compiler pass itself
(`FilPizlonator.cpp`) or LLVM proper -- and even then, on a constrained box it
will not fit (a RelWithDebInfo+assertions LLVM build wants ~10-15 GB and its
intermediates overflow a small `/tmp` tmpfs, while `configure_llvm.sh:42` also
hard-requires `lld`). So for anything short of a pass change, take the lean path
below; never reach for `build_base.sh` / `build_all*.sh`.

### The lean path: build a musl or glibc slice by reusing the existing clang

To compile and run tests against a libc other than the one currently installed
-- e.g. verify a runtime change under musl when `pizfix/` holds glibc, or the
reverse -- reuse the existing `build/bin/clang` and rebuild ONLY the libc +
runtime layers into a fresh `pizfix`, then restore. The recipe is identical for
both libcs; only the two libc-layer scripts differ (musl: `build_yolomusl.sh` /
`build_usermusl.sh`; glibc: `build_yolo_glibc.sh` / `build_user_glibc.sh`).

1. Point `TMPDIR` at real disk first (`export TMPDIR=<tree>/tmp-build`): clang
   writes intermediate `.s` files there, and a small `/tmp` tmpfs fills and
   fails the compile with `No space left on device` even when the main disk has
   room.
2. Back up the working install -- both together, they are a matched slice:
   `cp -a pizfix pizfix.bak && cp -a build build.bak`. `build/` (the clang) is
   reused UNTOUCHED; only `pizfix/` is rebuilt.
3. `rm -rf pizfix` for a clean install dir. Do NOT delete `build/`.
4. Build the layers in order, all with the reused clang -- this is exactly
   `build_base.sh` minus its two clang steps (configure_llvm, build_clang):
   `./build_compiler_rt.sh` (produces `libyolort.a`) -> `./build_yolounwind.sh`
   -> `./build_os_include.sh` -> the yolo libc (`build_yolomusl.sh` or
   `build_yolo_glibc.sh`) -> the runtime -> the user libc (`build_usermusl.sh`
   or `build_user_glibc.sh`). For the runtime, apply the `filc_native.h`
   gen-order workaround from the gotcha above -- gen the header first, then
   build in place, without `clean.sh`:
   `cd libpas && ruby src/libpas/generate_pizlonated_forwarders.rb
   src/libpas/filc_native.h && ./build.sh`. Skip `build_cxx.sh` unless a C++
   test needs `libc++`; skip minilute/sarcasm.
5. Test against the freshly built `pizfix` (the tree default):
   `ruby filc/run-tests -v -f '<pattern>'`.
6. Restore the original slice regardless of outcome:
   `rm -rf pizfix build && mv pizfix.bak pizfix && mv build.bak build`.

### Support BOTH musl and glibc when changing Fil-C; build glibc-only for our own use

Fil-C ships two libc flavours -- its bundled musl (yolomusl / usermusl) and a
glibc variant (the `build_all_glibc.sh` / `*_glibc.sh` scripts). Two standing
rules follow:

- ANY change committed to the Fil-C repo (a fork PR, a runtime or libc patch)
  MUST keep BOTH the musl AND the glibc build working, and must NOT assume a
  single architecture. A musl-only or x86_64-only change is rejected upstream
  precisely because it breaks the glibc build; guard libc/arch specifics behind
  the right `#if`/config instead of hard-coding one, and check both build paths
  before pushing.
- For OUR OWN builds -- the toolchain we install and run XD and its tests
  against -- build GLIBC-only. glibc provides the reentrant resolver
  (`res_ninit` / `res_nquery`) and the full glibc surface, so code that needs
  them (QDnsLookup, for one) works with no musl-specific workaround and no raw
  DNS shim. Prefer `build_all_glibc.sh` (or the `*_fast_glibc` variant) and
  point our `pizfix`/`build` at the glibc result.

`filc/run-tests` needs one thing: a `clang` sibling to a matching
`pizfix`. It invokes `<pizfix>/../build/bin/clang` (pick the pizfix with
`--pizfix`), and that clang locates its sysroot as `../../pizfix`
relative to its own real path -- so `build/` and `pizfix/` must sit
together under the tree root. A stripped binary release (`~/.fil-c/filc-
<ver>-linux-x86_64/`) already ships a working `build/bin/clang` (~170 MB,
NOT the multi-GB source build); copying its `build/` next to a source
`pizfix/` is enough to compile tests without ever building clang.

Version MUST match across the slice. A clang from release X against a
`pizfix` from release Y is an ABI-slice mismatch (codegen emits calls the
other release's `libpizlo` does not implement the same way); it may link
and still misbehave, so a pass/fail there proves nothing. Verify before
trusting a run: compare `build/bin/clang --version` against
`strings pizfix/lib/libpizlo.so | grep 'version:'`.

Two gotchas that bite when doing a partial rebuild:

- `build/bin/clang` is NOT a host compiler. It instruments by default --
  its output is a Fil-C binary (interpreter `ld-fil1-x86_64.so`, linked
  against `libpizlo.so`), and its driver always injects `-lpizlo` +
  `filc_crt.o`, so it cannot produce the native libpas objects. The native
  runtime is built by a SEPARATE host compiler, `HOST_CLANG` (libpas
  Makefile default: the system `clang`), while only `filc/src/*.c` go
  through `FILC_CLANG = build/bin/clang`. `HOST_CLANG` must be a NATIVE
  clang -- see the cost note below; g++ is NOT a working fallback on modern
  toolchains despite the Makefile's commented g++ recipe (libpas is written
  for clang -- clang-only `#pragma`s and `PAS_COMPILER(CLANG)` paths -- and
  gcc 15's `-Werror=pragmas` / `-Werror=expansion-to-defined` reject it even
  with the documented g++ suppression flags).
- `build_base.sh` opens with `rm -rf pizfix`. Never run it for a partial
  rebuild -- it wipes the install. Call the specific layer script instead.
- A fresh single-core (`-j1`) `build_runtime.sh` can die with
  `filc_native.h file not found` while compiling `filc_native_forwarders.c`.
  Both are generated (`libpas/common.mk`: `ruby
  src/libpas/generate_pizlonated_forwarders.rb src/libpas/filc_native.h`),
  but the header is not listed as a prerequisite of the forwarders object,
  so the forwarders can compile before it is generated. Fix: run that ruby
  command by hand, then resume with `make -f Makefile -j1` in `libpas/` --
  do NOT re-run `build_runtime.sh`, its `clean.sh` deletes the header again.

Getting a `HOST_CLANG` cheaply -- NDK vs LLVM. Only the RUNTIME layer
(`build_runtime.sh` -> libpas -> `libpizlo.so`) needs a native host clang;
usermusl (`build_usermusl.sh` -> `libc.so`) uses `FILC_CLANG` and needs no
host clang at all. Since g++ does not work (above), you need a native clang
on `PATH`. Cheapest first:
- If the box already has a system `clang`, use it -- zero download; the
  Makefile default (`HOST_CLANG ?= clang`) picks it up with no flags.
- Otherwise `apt-get install clang` (the distro LLVM binary). This is the
  cheaper of the two install options: a few hundred MB of `.deb`s, drops a
  ready `clang` on `PATH`. Verified good: `apt` clang 21 built libpas fine
  as `HOST_CLANG`.
- The Android NDK also ships a usable native clang, but it is the MORE
  expensive download (~700 MB+ compressed, ~2.5 GB unpacked) and you use
  only its `clang` -- reach for it only when apt clang is unavailable, e.g.
  an offline box that already has an NDK on disk.
- NOT an option: the multi-GB LLVM/Clang SOURCE build (that is for changing
  the compiler pass), and the release's `build/bin/clang` (it is the Fil-C
  clang, cannot emit native code).
So the ranking is: existing system clang (free) > `apt install clang`
(cheap) > Android NDK (expensive) >> LLVM source build (only if you are
changing the pass).

To COMPILE and LINK test binaries after a partial runtime rebuild, the
`pizfix/lib` the fork clang links against must also carry the toolchain CRT
objects (`filc_crt.o`, `crt{begin,i,n,end}.o`); a runtime-only rebuild may
leave `filc_crt.o` absent, and the link then fails with
`cannot find .../pizfix/lib/filc_crt.o`. Copy the missing CRT objects from a
version-matched release `pizfix/lib` (they are toolchain-level, unchanged by
a `libpizlo`/`libc.so` rebuild).

A source tree can look "built" yet be unusable: the runtime libs
(`pizfix/lib/libpizlo.so`, `libc.so`) can be present while the user
headers (`pizfix/include`, `pizfix/musl-include`) are empty -- e.g. after
someone deletes `build/` and prunes headers to reclaim disk. Compiles
then fail with `'dlfcn.h' file not found` and the like. Check
`pizfix/include` is populated, not just `pizfix/lib`, before concluding
the tree is ready.

## After a fork build finishes: ask before updating the `$PATH` Fil-C

A freshly built Fil-C fork (the `build/bin/clang` under whatever tree you
compiled) is NOT automatically the one downstream work uses -- every consumer
build and test picks up the first `clang` / `clang++` on `$PATH`, usually a
separate stripped release (e.g. `~/.fil-c/filc-<ver>-linux-x86_64/build/bin`).
So whenever a fork build completes, ASK the user whether the version on `$PATH`
should be updated to the one just built. Do not assume either way, and do not
silently re-point `$PATH` yourself.

Why ask, and why it is the user's call: the two can diverge in ways that
quietly change results -- the `$PATH` release may lag the fork you just built,
missing the very fix that motivated the build (e.g. a `dl_iterate_phdr` runtime
patch a network binary needs to run at all). But `$PATH` is the user's
environment; re-pointing it affects every later build in and beyond the session.

If they say yes, "update" means a VERBATIM COPY of the fork's already-built
binary onto the `$PATH` install -- copy the fork's `build/` (and its matching
`pizfix/`) over the installed one as-is. Do NOT rebuild for this: the fork is
normally already built (that is what just finished), so a rebuild only applies
when the fork is not actually built yet, or its sources changed after the last
build. Keep the slice matched (the version rule above): copy BOTH `build/` and
`pizfix/` together, never the clang alone -- the functional difference (e.g. a
`dl_iterate_phdr` runtime fix) usually lives in `pizfix/`, not the clang.

## Fil-C-Light: a source-only light replacement repo from an upstream tag

`~/projects/filc-light` is a deliberately light-weight stand-in for the full
`~/projects/fil-c` checkout: it holds the Fil-C sources at a chosen UPSTREAM
release tag, stripped of prebuilt binaries, so a constrained box can carry what
the consuming project (XD) needs to build its Fil-C toolchain without the
multi-GB working tree. It is currently based on tag `v0.684`; the same procedure
re-bases it on a later tag when one is wanted.

Constraints for creating it and for re-basing it on a future tag:

- SINGLE commit only. The repo's entire history is one commit whose message is
  `Initial commit (based on v<tag> tag of Fil-C upstream).` (for the current
  basis, `v0.684`). Re-basing on a new tag does NOT append a second commit onto
  the same lineage; it produces a fresh single-commit state for that tag. Follow
  `git.md` for the commit (committer == author, `+0000`, no AI trailer).
- Low disk, so do NOT clone Fil-C again. Fetch the wanted tag INSIDE the existing
  `~/projects/fil-c` (fetch the tag there, and/or check it out there), then COPY
  only what is needed into `filc-light`. Never spend disk on a second full clone.
- Keep SOURCE code; drop non-source binaries. Remove every prebuilt and/or
  non-source binary artifact UNLESS it is required to build the Fil-C compiler
  the consuming project uses. A binary the compiler build genuinely consumes (a
  bootstrap object, a checked-in blob the build reads) stays; build OUTPUT,
  prebuilt release binaries, test logs, and the like go.
- Keep BOTH libc slices working. filc-light must still support every libc variant
  Fil-C supports, glibc AND musl, so keep the sources and scripts both slices
  need (see "Support BOTH musl and glibc" above); do not prune one slice's files
  to save space.
- It is a SOURCE repo, not a binary backup. Preserving an already-built runtime
  before a rebuild (an existing `libpizlo.so` / `libc.so` / `clang`) is a
  separate concern handled in `~/projects/fil-c`, not by filc-light.

### Universal build: one toolchain archive for any Linux

The universal build is the Fil-C toolchain archive meant to run on other Linux
distributions, not only on the host that built it. filc-light's `build.sh` makes
it with no extra steps:

    ./build.sh --universal      # aliases: --static, --general

- What it links statically: the clang driver gets libstdc++ and libgcc folded in
  (`LLVM_STATIC_LINK_CXX_STDLIB=ON`, `-static-libgcc`), so it no longer depends
  on the host's C++ runtime version. glibc stays dynamic on purpose: a fully
  static-glibc clang is impractical (NSS, `dlopen`), and glibc is backward
  compatible. The runtime in `pizfix/` (libpizlo, Fil-C's own libc and libc++)
  ships its own libc, so it never depends on the host's.
- Where it runs: on any Linux whose glibc is at least as new as the newest
  `GLIBC_` symbol version the clang binary needs. `build.sh` prints that floor
  after packing ("clang needs glibc >= X") and writes it into the release text.
  The floor comes from the BUILD host's glibc, so for the widest reach, build on
  the oldest distribution it must support (an old-distro container, for
  instance).
- Where it builds: every from-source build runs in the build folder beside the
  tree, `../build/filc-light` (`-d <dir>` overrides it), a mirror of the tree
  that upstream's scripts build in unchanged. The tree's own `build/` and
  `pizfix/`, the toolchain in use, change only once the ENTIRE build is done;
  `--sync[=<regexp>]` updates the portions whose keyword matches (`clang`,
  `crt`, `unwind`, `osinc`, `yolo`, `pas`, `libc`) right after each builds.
- What it costs: the build folder keeps every object, so switching between the
  host-only and the universal linkage only re-links clang (cmake reconfigure
  plus `ninja`), never a full LLVM rebuild; only the very first build in a new
  build folder compiles LLVM from scratch. An existing `pizfix/` runtime is
  reused as is, since it does not depend on how clang links its C++ runtime.
- What it produces: `dist/filc-linux-universal-<arch>.xz`, which `build.sh` then
  publishes on the latest release of the compiler repo beside the host-specific
  `filc-<distro>-<arch>.xz`, labelled with the glibc it needs, and regenerates
  the release's name and text from all its assets (see its `--no-upload` and
  `--publish` flags; `--publish` with no archive regenerates the page only). The
  default download mode tries the host-specific archive first, then this one.
- How to check one: `readelf -d build/bin/clang-<ver>` names no `libstdc++` and
  no `libgcc_s` among its `NEEDED` entries.

## Running QtTest binaries under Fil-C

A test binary built with the QtTest library and compiled under Fil-C MUST be
run with the `-nocrashhandler` argument -- treat it as the DEFAULT for every
such run, not an opt-in. `QTest::qExec` installs a `FatalSignalHandler` whose
constructor calls `sigaltstack()` (syscall 131), which Fil-C refuses
(`bad syscall: 131`), so the process panics at startup before a single test
runs. `-nocrashhandler` is QtTest's own switch to skip that handler, and
nothing is lost by it under Fil-C: the handler only exists to print a
backtrace when a test crashes, and Fil-C already turns every memory error
into a deterministic, well-located panic of its own.

    LD_LIBRARY_PATH=<fil-c lib dir> ./tst_foo -nocrashhandler

## Every Fil-C build carries debug symbols -- the panic backtrace is useless without them

Fil-C's whole value is that a memory error becomes a deterministic panic WITH a
backtrace. That backtrace is only actionable when the binary (and every library
in the failing stack) was built with debug info: without it each frame prints as
`<somewhere>` with no file or line, and a use-after-free cannot be root-caused.

- So treat a DEBUG, SYMBOLIZED build as the DEFAULT for EVERY Fil-C build --
  the app/test AND every Fil-C library it links (libQt5Core, libQt5Network, ...).
  Never ship a Fil-C build stripped or at `-g0`; a release-style Fil-C build that
  cannot be traced defeats the point of using Fil-C at all.
- Concretely: build with `-g` retained (do not strip), and prefer debug configs
  -- for qmake, `CONFIG+=debug` / `CONFIG-=release`, or add `-g` to
  `QMAKE_CXXFLAGS`/`QMAKE_LFLAGS`; keep optimization if you like (`-Og`/`-O1`
  read better than `-O2`, but `-O2 -g` still symbolizes).
- If a panic still shows `<somewhere>` frames, the culprit library was built
  without `-g`: rebuild THAT library with symbols before trying to read the
  trace. Do not attempt to root-cause a Fil-C panic off unsymbolized frames.
- CAPTURE, then LOCALIZE, then CLASSIFY. The panic prints to STDERR at the instant
  of the fault and is gone if not captured -- redirect stderr to a file (or run
  under `script -qec`) so the trace survives the run. A frame's FUNCTION name comes
  from the ELF symbol table even at `-g0`, so even an unsymbolized trace lets you
  LOCALIZE the faulting frame to a function (read the DEEPEST non-`<runtime>`,
  non-libc frame -- the top frame is usually just `__libc_start_call_main`/`main`);
  the file:line needed to CLASSIFY the violation (use-after-free vs out-of-bounds vs
  null vs type-confusion) is exactly what `-g` adds. So a bare `CONFIG+=memory_safe`
  build (which defaults to `-O2` with no `-g`) is enough to REPRODUCE and localize a
  panic but NOT to classify it -- add `-g` (per above) before trusting any
  root-cause. For a FLAKY panic, reproduce the triggering condition first (e.g. a
  contended/leftover peer, or a specific run order) -- a clean run that does not
  panic yields no trace to symbolize, and "it passed once" is not a classification.

## Build debug only, unless the user explicitly asks for release

Only a debug build checks `Q_ASSERT` (release defines `QT_NO_DEBUG`, which
compiles every assert away), so every Fil-C build and test run is debug by
default. Build release only when the user's request names a release build.

- In XD's own `build.sh --memory-safe --filter` build, `--debug` does NOT make
  a debug build: build.sh gives qmake no `CONFIG+=<mode>` there, and
  `qconfig.pri` adds its default `release`. Pass the variant to qmake after
  build.sh's own `--`, as plain `CONFIG` values with XD's
  `no_debug_and_release` flag (see "Build debug first" in
  `platforms/qt.md`, which also says why not after qmake's `-after`):

      ./build.sh --memory-safe --filter '<path-regexp>' \
          -- CONFIG+=no_debug_and_release CONFIG-=debug_and_release \
          CONFIG-=build_all CONFIG-=release CONFIG+=debug

  For release, when asked: the same with `CONFIG-=debug CONFIG+=release`.
- **Check that a build really is debug before trusting a test run.** A
  project's `Makefile` has a `# Command:` line showing `...
  CONFIG+=debug`, and its `DEFINES` line holds no `-DQT_NO_DEBUG`. A QtTest
  run's `Config:` line names the config of the QtCore it loaded: it must say
  "debug build", not "release build".
- A build dir made before the mode switch keeps its old Makefiles
  (`--rebuild` alone only cleans and rebuilds), so after changing mode pass
  build.sh's `--qmake` together with `--rebuild=<path-regexp>` for the
  projects to rebuild, which re-runs qmake on them first. On Linux a module's
  debug and release builds share one file name in `lib/`, so whichever was
  built last is the one loaded; rebuild in debug every Fil-C library whose
  asserts the run must check (QtCore, QtNetwork, QtTest, ...).

## Building Qt under Fil-C: the version-tag crash and `QT_NO_VERSION_TAGGING`

Compiling a Qt module (or anything that includes `<QtCore/qglobal.h>`) under
Fil-C can abort the compiler itself with

    UNREACHABLE executed at .../Instrumentation/FilPizlonator.cpp:415!
    (Error parsing module asm)

**Root cause.** It is NOT `QT_NO_VERSION_TAGGING`, and NOT SIMD/intrinsics
(the crashing files often just happen to be the `_ssse3`/`_sse4`/`_avx2`
variants -- coincidence, every TU is affected). The real cause is Qt's version
tagging: `qversiontagging.h` emits module-level inline assembly

    asm(".section .qtversion, \"aG\", @progbits, qt_version_tag, comdat\n" ...)

into every translation unit that is NOT building QtCore itself. Fil-C's
instrumentation pass (FilPizlonator) has its own tokenizer for module-level
asm, and it cannot parse this snippet (the `@GOT` reloc / parenthesised
`.long` expression), so it hits `llvm_unreachable`. QtCore builds fine only
because `qversiontagging.h` already suppresses the tag when
`QT_BUILD_CORE_LIB` is defined.

**`QT_NO_VERSION_TAGGING` is a suppressor, not the fix for the cause.** It is a
stock Qt define that makes `qversiontagging.h` take its "emit no tag" branch.
Passing `-DQT_NO_VERSION_TAGGING` on the compile line (or `DEFINES +=` in the
module `.pro`) therefore dodges the crash per module. Use it when you must NOT
touch Qt's headers -- e.g. a stock/read-only Qt checkout, or a quick one-off
build of a single module.

**Preferred fix: guard the header once with `__FILC__`.** The Fil-C clang
always defines `__FILC__` (=1). Adding `|| defined(__FILC__)` to the first
`#if` of `qversiontagging.h` (beside `QT_BUILD_CORE_LIB` /
`QT_NO_VERSION_TAGGING` / `QT_STATIC`) makes the tag vanish under Fil-C for
EVERY module and every consumer automatically, with no per-`.pro` flags to
remember and no way to forget one. This matches the existing `__FILC__`-guarded
pattern used elsewhere in the XD Fil-C port.

**So: is `-DQT_NO_VERSION_TAGGING` still needed?** Once the `__FILC__` guard is
in the header, NO -- it is redundant. The header already takes the no-tag
branch under Fil-C, so any `-DQT_NO_VERSION_TAGGING` on module compiles (and
any `DEFINES += QT_NO_VERSION_TAGGING` added to a `.pro` before the guard
existed) is a harmless no-op and can be dropped. Keep `-DQT_NO_VERSION_TAGGING`
in your toolkit only as the fallback for the header-untouchable case above.
Either path removes the SAME asm; they are not additive, so never reach for
both.

## Building Qt GUI under Fil-C: `GL/gl.h` not found

QtGui pulls in `<GL/gl.h>` (and `<KHR/khrplatform.h>`), which the Fil-C musl
sysroot does not ship, so a QtGui/QtWidgets build fails with
`fatal error: 'GL/gl.h' file not found`. Do NOT add `-I/usr/include` (it drags
glibc headers into a musl build). Instead drop the self-contained GL/KHR
headers into the Fil-C sysroot's own include dir -- the one the clang lists
under "search starts here", i.e. `<fil-c>/pizfix/include` -- so `<GL/gl.h>`
resolves with no extra `-I`:

    cp -rn /usr/include/GL  <fil-c>/pizfix/include/GL
    cp -rn /usr/include/KHR <fil-c>/pizfix/include/KHR

This only satisfies the compiler; the Fil-C build is for memory-safety
checking, not actual GL rendering, so the headers alone are enough.

## Qt modules

Which Qt5 modules must exist as Fil-C builds -- not the stock native libs -- before the
client-windows dependency set links and `tests/auto` runs, how to tell the two apart, and
how to build a missing one.

A module's `.so` is a Fil-C build only if it was compiled with the fork clang; the give-away
is its `NEEDED` list. A Fil-C lib pulls `libpizlo.so` + `libc.so` (musl) + `libc++`; a stock
native one pulls `libc.so.6` + `libstdc++.so.6`. One line tells them apart:

    readelf -d lib/libQt5Concurrent.so.5.6.6 | grep -oE 'libpizlo\.so|libc\.so\.6'

A native lib left in `lib/` is the usual reason a Fil-C test link fails with undefined Qt
symbols -- the classic being `QFutureInterfaceBase` from a native `libQt5Concurrent` -- and
it is NOT a Fil-C bug, just the wrong ABI in the link. Rebuild that module under Fil-C and
the link clears.

To build one: `qmake` its `src/<mod>/<mod>.pro` with the fork toolchain, then `make`; the
`.so` installs straight into `xd/lib/`, replacing the native one.

    qmake-linux -spec mkspecs/linux-g++ -xspec mkspecs/linux-g++ \
        QMAKE_CXX=<fork>/clang++ QMAKE_CC=<fork>/clang \
        QMAKE_LINK=<fork>/clang++ QMAKE_LINK_SHLIB=<fork>/clang++ \
        -o Makefile src/<mod>/<mod>.pro

The version-tag crash and the `GL/gl.h` gap (both above) are the only per-module gotchas;
with the `__FILC__` guard in `qversiontagging.h` and the GL/KHR headers in the sysroot,
each module builds with no extra flags.

### Needs for common apps and testing

The full set to have as Fil-C builds for the client-windows deps and the auto tests:

- **QtCore** -- everything depends on it; build it first.
- **QtGui**, **QtWidgets** -- any GUI app, and the widgets/gui tests.
- **QtNetwork** -- sockets/HTTP; the network tests and the bundled `server-dummy`.
- **QtSql** -- the sql tests and any DB-backed app.
- **QtTest** -- every `tst_*`; the link dependency of the whole suite.
- **QtConcurrent** -- `QtConcurrent::run`/map/filter; pulled in (through
  `QFutureInterfaceBase`) by many corelib and "other" tests even when the test itself is
  not about concurrency, so it blocks a large slice of the suite until it is Fil-C.
- **QtXml** -- QDom; the xml tests and some tools.
- **QtPrintSupport** -- the widgets tests that touch printing / print dialogs.
- **QtOpenGL** -- the `opengl` tests and any `QGL*` code (compiles for the memory-safety
  check only; there is no real GL context in the sandbox).
- **QtDBus** -- the dbus tests, and only when a session bus is present (the suite skips
  them otherwise); not needed by the Windows client itself.
- **QtRemote** (XD-specific) -- `tests/auto/remote` and the client's IPC layer.

Host tools -- `moc`, `qmake`, `rcc`, `uic`, and the bootstrap lib -- stay NATIVE: they run
at build time and must not be instrumented.

Build order follows the link graph: Core first; then Concurrent / Xml / DBus / Network /
Sql / Gui off Core; then Widgets and OpenGL off Gui; then PrintSupport and Remote off
Widgets/Core.
