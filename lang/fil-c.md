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

## A Fil-C failure without a panic: a native build tells whose bug it is

A test that fails or hangs under Fil-C without any Fil-C panic (no memory-safety
error, no `filc panic` or `filc safety error` line) did not need Fil-C to show
its bug; hence the same test built with the normal compiler tells whose bug it
is.

- Build and run that test with the normal (native) compiler. A failure there too
  is a bug of our own code (the test, or the library it tests): fix that code,
  not Fil-C.
- A failure under Fil-C only, with no panic and no other reason, is a bug of
  Fil-C-Light (its runtime, libc, or compiler): fix it there, and leave the
  test's code as it is.
- A Fil-C panic is a memory error of our own code; fix our code (see "A slow or
  hung Fil-C run is a bug to sample" above for a hang).
- Never rebuild Fil-C's old code to prove a Fil-C-Light change was the one a
  failure needed. When that is already certain (the failure went away with the
  Fil-C-Light change alone, nothing else changed), there is nothing left to
  prove; when it is not, the native build above answers it instead.
- XD's `lib/` and `bin/` are shared by every build dir (see "Build only through
  `build.sh`" in `platforms/qt.md`); hence a native XD build first saves the
  Fil-C libraries it replaces there, and puts them back once the native run is
  done.

## Builds and runs target Fil-C; a quick compile check may stay native

Every build and every run of a binary of a Fil-C project (its tests, its tools,
and its apps) goes through Fil-C: in XD, `./build.sh --memory-safe --debug`. Two
native builds are allowed: the triage of a failure without a panic (see the
section above), and a build that only checks whether something builds.

- Don't pass `--memory-safe` when checking if something builds: the result is
  disposed of anyway, hence there is no need to slow the build down with Fil-C
  (such as a check that each commit of a history rewrite still builds).
- Such a check links against native libraries only. In XD, `lib/` holds the
  Fil-C build of Qt; hence a native check covers what links no Qt library of
  `lib/` (a tool that links the static Qt), and a test that needs `lib/` waits
  for the Fil-C build. Build the check in a build folder of its own
  (`build.sh -d <folder>`), and rebuild with Fil-C what it wrote into the
  shared `lib/` and `bin/` before a Fil-C run uses them.

A quick compile check is not a build, and it may stay native:

- It is a syntax-only compile of the changed sources (`g++ -fsyntax-only` or
  `clang++ -fsyntax-only`, given the build's defines and include folders): it
  writes no object, links nothing, and runs nothing. Hence it catches a typo in
  seconds, before a Fil-C build that takes minutes.
- It never stands in for the build: what shows that a change compiles, links,
  and works is the Fil-C build and its run. Report a change as built or tested
  only after those.
- Keep the two apart in words as well: "build" and "run" always mean the Fil-C
  build and its run; a quick check is called a quick check.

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

### A change that keeps the behavior: prove it with a tiny test, not a rebuild

When the binaries already built work, and a change keeps what they do (a
refactor, a cleaner or stricter rule that yields the same result, a comment, a
build-script tidy-up), do not rebuild the toolchain or the packages to show it
is right. Write a tiny test of exactly the logic that changed, run it, and keep
the binaries you have:

- a make rule: expand the old and the new rule side by side over every argument
  its call sites pass, for every configuration (prefix) in use, and compare;
- a C change inside a large build: compile only the objects that include it, in
  the existing build folder (glibc: `make -C <src>/<subdir>
  objdir=<build> <build>/<subdir>/<obj>.os`), and check their symbols;
- a function's behavior: a small C program or harness that calls it, or a case
  in the project's spec (`tests/build.spec.sh`) with stubs;
- a program not built yet: build that one target and run it in a scratch
  folder, not the whole library around it.

Rebuild only when shipped bytes must change: a behavior change users need (a fix
to what a binary does), and then only the portions whose sources changed (never
the compiler for a libc or runtime change). When unsure whether the behavior is
the same, the tiny test decides; a rebuild is not the way to find out.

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

## Only a `--nightly` build gets its RAM through `tools/free-RAM.md`

Fil-C-Light's `build.sh --nightly` compiles LLVM and its clang from source,
which can need more RAM than the box has free, and under that pressure Claude
Code may stop its own background shells, the job among them. A build that
turns into one does too (see "`build.sh`: the build modes" and "`--archs` and
cross-compiling"): a `--rebuild` or `--clean` whose regexp matches `clang`, a
build with no prebuilt toolchain to fetch, or a foreign arch. Building and
running code with a Fil-C clang is not such a job: Qt's and XD's builds and
tests, and Fil-C-Light's default build (it keeps the prebuilt clang), run as
ordinary background tasks (`waiter.md`), never through `free-memory.sh`.

Give a `--nightly` build its RAM the way `~/AGENT-tools/tools/free-RAM.md`
says: detach the job, end its waiter command with the Claude restart that file
describes, then let `free-memory.sh` free RAM and exit Claude Code, which the
waiter restarts once the job ends.

- Do not name or suggest the Claude Code setting that turns that stopping off
  (`CLAUDE_CODE_DISABLE_BG_SHELL_PRESSURE_REAP`) anywhere you write: replies,
  reports, scripts, and rule files other than this line.
- A job such a stop already ended restarts the same way: detached, with that
  waiter command, after `free-memory.sh` freed the RAM.
- A session that waiter restarted does the same for every such job it
  starts again (a rerun after a fix included): detach it, then exit through
  `free-memory.sh`, instead of waiting on it.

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

`~/projects/fil-c-light` (formerly `filc-light`) is a deliberately light-weight
stand-in for the full `~/projects/fil-c` checkout: it holds the Fil-C sources at
a chosen UPSTREAM release tag, stripped of prebuilt binaries and of everything
but the glibc and musl slices; hence a constrained box can carry what the
consuming project (XD) needs to build its Fil-C toolchain without the multi-GB
working tree. It is based on tag `v0.686`: its root commit is that tag's tree
(minus what the rules below drop), and its own commits sit on top.

### What goes in which Fil-C-Light sub-section

The section's opening paragraph only says what the repo is; every rule about it
lives in a sub-section. Each sub-section below holds its own topic only.
Behavior of filc-light's `build.sh` that every build mode shares (the build
folder, syncing the tree, `--clean`/`--rebuild`, archives and publishing) lives
in its own sub-section, never inside "Universal build". "Universal build" holds
only what `--universal` itself changes; where it needs a shared option, it names
it in at most one short clause and points to that option's sub-section for the
details, instead of repeating them. A new shared option gets its own sub-section
(or joins the one it belongs to), not a bullet under "Universal build".

### The base: the upstream tag, later tags, and the upstream repo

- The root commit is `Initial commit (based on Fil-C upstream v<tag>, commit
  <short sha>).` and holds the tag's tree as it is (minus what the rules below
  drop). Follow `git.md` for every commit (committer == author, `+0000`, no AI
  trailer).
- A later tag is taken in the way the user asks for that tag: either a rebase
  of the whole branch onto a new root commit made from the new tag (as for
  v0.686, `rebase-date --root`), or the wanted upstream commits picked one by
  one onto the current branch as patches. Never decide that alone.
- Upstream lives ONLY in a separate repo, never inside filc-light or any of its
  sub-repos (the submodules, such as `3rd-party/fil-c-llvm/`). Never `git
  fetch` or `git pull` upstream (a tag, a branch, a commit) into the filc-light
  repo or a sub-repo, not even into a local-only ref: the fetched objects, the
  auto-followed tags (`v0.6xx`, `llvmorg-*`) and the promisor config of a
  blob-less fetch stay in its object store and slow every git command there,
  pushed or not.
  - Every clone of upstream is SHALLOW: it starts at the one commit filc-light
    is already based on (currently tag `v0.686`) and grows only by the newer
    commits fetched on top. Never clone or fetch its older history (no full
    clone, no `--unshallow`, no `--deepen`, no fetch without a shallow limit).
    - Create it as `git clone --depth=1 --branch v<base> --no-checkout
      https://github.com/pizlonator/fil-c.git ~/projects/fil-c-upstream`.
    - Fetch a newer tag with the base cut off: `git fetch --no-tags
      --shallow-exclude=v<base> origin tag v<new>`. A plain fetch would follow
      merged side branches (pull requests based on older commits) back through
      the whole history.
    - Read logs and diffs there (`git log v<base>..v<new>`, `git diff
      --name-only v<base> v<new>`, `git show <sha>`). A commit right after the
      base is a shallow boundary (its parent is cut); hence diff it against the
      base explicitly (`git diff v<base> <sha>`) instead of `git show` or
      `format-patch`.
    - When filc-light moves to a newer base, the upstream repo's base moves with
      it: re-create the clone at the new base (or `git fetch --depth=1 origin
      tag <new-base>`, drop the older tags and run `git gc-force`); hence it
      never keeps history below what filc-light is based on.
  - To take a commit into filc-light, export it there (`git format-patch -1
    <sha>`, or `git diff <a> <b> -- <paths>`) and apply the patch in filc-light
    (`git am -3` / `git apply -3`), never cherry-pick across a fetch.
  - A sub-repo takes a newer upstream version the same way, as one new commit
    on top of its own history: `git diff --binary <old-tag> <new-tag> --
    <the sub-repo's folders>` in the upstream repo, applied in the sub-repo
    (`git apply -3`, or into a temporary index while a build uses its working
    tree), then the sub-repo's version tag `v<new>` on that commit. The older
    version's commits and tag stay, and that version is not tested again.
  - If an upstream fetch slipped into filc-light anyway, delete its refs (the
    fetched tags, any `refs/upstream/*`, `FETCH_HEAD`), drop the
    `remote.<url>.promisor` / `partialclonefilter` config, and run `git gc-force`.
- Keep SOURCE code; drop non-source binaries. Remove every prebuilt and/or
  non-source binary artifact UNLESS it is required to build the Fil-C compiler
  the consuming project uses. A binary the compiler build genuinely consumes (a
  bootstrap object, a checked-in blob the build reads) stays; build OUTPUT,
  prebuilt release binaries, test logs, and the like go.
- The root carries the glibc and musl slices only, to stay small: keep the
  sources and scripts both need (see "Support BOTH musl and glibc" above) and
  never prune one of them to save space. Any further libc flavor of upstream
  (cosmo, from v0.686) stays out of the root and lives in its own optional
  submodule repo (see "Optional cosmo: the `fil-c-cosmo` submodule").
- It is a SOURCE repo, not a binary backup. Preserving an already-built runtime
  before a rebuild (an existing `libpizlo.so` / `libc.so` / `clang`) is a
  separate concern handled in `~/projects/fil-c`, not by filc-light.

### Upstream's binary packages: musl `filc-*` and glibc `optfil-*`

Upstream (v0.685) ships two kinds of binary package, and neither is the in-tree
glibc build. A filc-light package must follow one of them, never invent a third:

- **`filc-<ver>-linux-<arch>.tar.xz`, the musl package** (`package-build.sh`):
  the in-tree musl build (`build/` + `pizfix/`), plus libc++ with its headers
  (`build/include/c++` and `build/include/<arch>-unknown-linux-gnu/c++`),
  license files and a README.
  - It works wherever it is unpacked through its own `setup.sh`, run once by the
    user. That script patches every library and program in `pizfix/` to
    `$PWD/pizfix/lib` (rpath) and `$PWD/pizfix/lib/ld-fil1-<arch>.so`
    (interpreter), and links `pizfix/os-include` to the host's kernel headers.
  - musl compiles almost no installation paths in; hence nothing else needs it.
- **`optfil-<ver>-linux-<arch>.tar.xz`, the glibc package** (`optfil/`): a fixed
  install at `/opt/fil`, the same path at build and use time. glibc compiles its
  `--prefix` into its binaries (gconv, locales, zoneinfo, getconf, ...); hence
  upstream picks one prefix that every machine has.
  - It is built in two stages. `build_filc.sh` makes the normal in-tree
    `pizfix/` toolchain as a bootstrap. `build_opt.sh` then runs as root
    directly in `/opt/fil`:
    - it builds both glibcs again with `--prefix=/opt/fil` (the yolo one with
      `libc_cv_slibdir=/opt/fil/lib`);
    - it renames the yolo libs into `lib/` (`ld-fil1-<arch>.so`,
      `libyolocimpl.so`, `libyolomimpl.so`, linker scripts naming
      `/opt/fil/lib/...`);
    - it copies `libpizlo.so`, the crt objects, the stdfil headers, libc++ and
      its headers from the bootstrap, and the bundled kernel headers
      (`optfil/kernel-include-<arch>`) into `include/`.
  - The layout is flat (`/opt/fil/{bin,lib,include}`), not `build/` +
    `pizfix/`. The driver supports it as `HasOptfil` (its real folder is
    `/opt/fil/bin`), next to `HasPizfix` (`pizfix/` beside its `build/`).
  - `build_package.sh` strips everything and tars `/opt/fil` as `fil/`.
  - The rest of `optfil/` is a whole userland in `/opt/fil` (sshd, PAM,
    Kerberos, coreutils, ...). A toolchain needs only the parts above.
- **Even the compiler stays off the host's glibc.** `optfil/fix_clang.sh`
  repoints the clang (`bin/filcc-clang-20`) at the package's own yolo glibc:
  `--set-interpreter /opt/fil/lib/ld-fil1-<arch>.so`, and
  `--replace-needed libc.so.6 libyolocimpl.so` (likewise `libm.so.6` and the
  host loader).
  - That loader finds no host libstdc++ or libgcc_s; hence such a clang links
    its C++ runtime in (upstream's `configure_llvm.sh` does so). filc-light's
    `build.sh` links the clang of every run that installs or packs the
    `/opt/fil` toolchain that way, even without `--universal`, and refuses to
    lay one out with any other clang.
- **The in-tree glibc build is for in-place use only.** The in-tree scripts
  pass `--prefix=$PWD/../pizfix`, which is right only where it was built: in
  the tree, on that machine. Upstream never packages that build.
  - filc-light runs those same scripts in its build folder and once packaged the
    result; hence its glibc paths pointed at the build folder. That is the
    mistake: package the glibc slice the `optfil` way, or make its paths
    relative to where it is installed.

### `build.sh`: the build modes

- The default (`./build.sh`) builds this tree's own parts, the runtime and libc
  layers, with the prebuilt clang of the compiler repo: it fetches the prebuilt
  toolchain, unpacks it into the tree first (unless `--no-sync`), builds the
  runtime with its clang, then syncs. A build folder whose clang was built from
  source keeps that clang (a prebuilt one would overwrite its LLVM build) and
  syncs it too; hence the tree's runtime always comes from the tree's clang.
  With no prebuilt toolchain to fetch, it builds as `--nightly`.
- `--nightly` builds everything from source, the clang from
  `3rd-party/fil-c-llvm/` included. `--rebuild` or `--clean` whose regexp
  matches `clang` with a build also means `--nightly`.
- The prebuilt toolchain is the published optfil package of the compiler
  sources' version (`optfil-<FILC_VERSION>-linux-<arch>.xz`). A build lays
  it out in the tree's own layout (the clang, its resource folder and
  libc++'s headers under `build/`, the rest under `pizfix/`, interpreters
  and linker scripts moved off `/opt/fil`), where the Fil-C driver finds
  it from any folder.
- Every Light toolchain is marked as one, apart from an upstream Fil-C (both
  name their clang alike): the file `share/fil-c-light.ini` beside the `bin/` of
  its clang, i.e. `<tree>/build/share/` and `/opt/fil/share/`. Its `[Version]`
  group holds `light=<version>`, `upstream=<version>` and
  `libc=<glibc|musl|cosmo>`, unquoted (QSettings reads them so). Both versions
  come from the repo's tags, read by shared functions (`filc_light_version`,
  `filc_upstream_version`, through `filc_find_git`): Light's own version is its
  nearest `X.Y.Z` tag, the upstream release its nearest `upstream-<version>` tag
  (without git or such tags: `1.0.0` and `0.680`). Hence a new Light version or
  upstream base is a retag of HEAD (`1.0.0`, `upstream-0.686`, ...), and a
  history rewrite moves those tags along. XD's build-handler (`bh_find_filc`)
  prefers a marked toolchain: it tries `/opt/fil`, `../fil-c-light`,
  `../filc-light`, `../../fil-c-light`, `../../filc-light`, then `../fil-c`,
  `../filc`, `../../fil-c`, `../../filc`, takes the first marked one, and only
  when none is marked the first working Fil-C clang. A clang counts as working
  only once it builds a small C++ program (`bh_compile_check_cxx`, a pass cached
  per compiler path and binary hash); hence a tree without libc++'s headers is
  passed over.
- `--no-download`, an internal flag like `--download` (`--help --internal`
  lists them), fetches no prebuilt toolchain (`--download` turns it back on):
  `--no-build` then fetches nothing, and the default build keeps the prebuilt
  clang its build folder already has, or builds as `--nightly` without one.
  `--only` disables all default operations (build, fetch, install, sync); only
  the steps the other flags ask for run, wherever `--only` stands.
- A fetched toolchain goes into the tree, or to `/opt/fil`, only once its clang
  runs here (for `/opt/fil`, through the package's own loader, before the
  install); a clang that does not fails the fetch and leaves the tree, or
  `/opt/fil`, as it was. After an install, the installed clang must run too.
- The sudo keepalive of `--install` ends with the run in every mode, and ends by
  itself once the run's shell is gone.
- `--no-build` alone only fetches it: with `--install` (the default, glibc) it
  installs it at `/opt/fil` in upstream's flat layout, through the package's
  own `setup.sh --unattended` as root (over what `/opt/fil` holds, as a build's
  install does); with `--no-install` it unpacks it into the tree as above. A
  foreign arch is skipped either way, as its toolchain never runs here.
- `--no-build --install` with `--musl` or `--cosmo` fetches the published
  installer package of that libc (`optfil-<libc>-<ver>-linux-<arch>.xz`), the
  one `--publish` uploads, and installs through it the way a build installs its
  own: at `/opt/fil-<libc>`, unless the user answers to share `/opt/fil`. A
  release without one gets the relocatable package (`filc-<ver>-linux-<arch>.xz`,
  or `cosmo-filc-<ver>-linux-<arch>.xz`) and lays out its installer first. Such a toolchain never goes into the tree, whose
  toolchain is glibc's; hence without `--install` it stops with an error.

### `build.sh`: the libc slice and `/opt/fil`

- `--glibc` (alias `--gnu`, the default) or `--musl` picks the slice. A Fil-C
  program always uses the toolchain's own libc, never the host's; hence the
  slice is what programs get: a musl toolchain cannot build glibc programs.
- A `--glibc` toolchain is packaged the way upstream's `optfil/` does it (see
  "Upstream's binary packages"): `optfil-<ver>-linux-<arch>.xz`.
  - `build.sh` builds it in the build folder, with no root, in the layout of
    upstream's `optfil/build_opt.sh`: both glibcs again for the `/opt/fil`
    prefix, as the portions `optfil-yolo` and `optfil-libc`, then the whole
    tree laid out anew in `optfil-root/opt/fil`, which `build_package.sh` packs
    (through its `OPTFIL_DESTDIR`).
    - Each of the two glibcs builds in its own folder there
      (`optfil-yolo-glibc-build`, `optfil-user-glibc-build`), kept when its
      sources did not change, like any portion. A changed source rebuilds only
      what depends on it; a changed make file (a `Makefile`, `Makeconfig`, a
      `*.mk` or `*.in`, `configure` and its inputs) configures it from scratch,
      as make tracks no flag those files set.
  - `--install` (alias `--setup`, the default) asks for the root password up
    front, as later steps need it, and, once the entire build is done, puts `optfil-root/opt/fil` at
    `/opt/fil` as root, over what it holds: an install only overwrites the
    files it ships and empties no folder, hence a caller who wants it empty
    empties it first. `--sync` whose regexp matches an
    `optfil-*` portion puts that portion's files there right after it builds.
    For this machine's arch only.
    - Under `--sync`, only what is needed reaches `/opt/fil`: after a build the
      portions this run built, after `--no-build` the package's portions the
      regexp matches. The layout lists each portion's files in
      `share/fil-c-light/portions/<keyword>.list`, shipped in the package. A
      `/opt/fil` with no toolchain yet, or a package without those lists, gets
      the whole package.
    - `--no-build --install` unpacks the downloaded package into a stage with no
      root, then installs it the same way, without the package's `setup.sh`.
  - `--no-install` (alias `--no-setup`) and a foreign arch leave `/opt/fil`
    alone and only pack.
  - `--no-sudo`, and `--headless` with no root password at hand, ask for no
    root and warn (in `build-handler.sh`'s layout): each install step that
    needs root runs not at all, and its command goes into
    `.filc-light-tools/root-steps.sh`, a script that does those steps with
    `sudo`; the run's end names it. What those steps read stays for them (the
    unpacked package, the installer). `--sudo` turns `--no-sudo` off again.
  - `optfil/` is upstream's v0.685 copy, trimmed to the toolchain, and is
    git-ignored. `build.sh` takes its kernel headers, `fix_clang.sh` and the
    packing scripts (`build_package.sh`, `build_finish.sh`, `setup.sh`) from it.
- A `--musl` toolchain builds in `<build folder>-musl`, as the two libcs cannot
  share a `pizfix/`. It takes the glibc build folder's clang (the clang does not
  depend on the libc); hence it never builds LLVM. It packs with upstream's
  `3rd-party/builds/package-build.sh` as `filc-<ver>-linux-<arch>.xz`
  (`PACKAGE_CLANG` picks a foreign arch's own clang).
- `--cosmo` builds the cosmo slice from the optional submodule, like `--musl`
  in its own `<build folder>-cosmo` with the glibc folder's clang, and packs it
  as `cosmo-filc-<ver>-linux-<arch>.xz` (see "Optional cosmo").
- Next to each such relocatable package, it packs an installer package of the
  same toolchain, `optfil-<libc>-<ver>-linux-<arch>.xz` (`<libc>` is `musl` or
  `cosmo`), and publishes it with the relocatable one. Both packages hold a
  relocatable toolchain; only the installer differs:
  - The relocatable package's `setup.sh` moves nothing: it patches the folder
    it was unpacked in (rpaths and interpreters to `$PWD`).
  - The installer package holds the toolchain as `fil.tar.xz` beside its own
    `setup.sh`, which extracts it at `/opt/fil-<libc>`, over what that folder
    holds, then runs the toolchain's `setup.sh` there. `--prefix=<dir>` picks
    another folder. `/opt/fil` is glibc's; hence the installer takes it only
    with `--share-opt-fil`, which `build.sh` passes once the user answered to
    share it.
  - That `setup.sh` is made from `3rd-party/automation/optfil-setup.sh.in`,
    with the libc and the version filled in.
  - A `--musl` or `--cosmo` install runs the installer package's `setup.sh`,
    as root when the folder needs root.
- `build.sh`'s `--install` steps live in `3rd-party/automation/bh-install.sh`,
  which `build.sh` sources: where a toolchain installs, getting root, the
  installer package, and installing through it.
- Archives use upstream's names only. `--universal` still sets the clang's
  linkage but no longer appears in a name. `--no-publish` is the default.

### libxcrypt: the `fil-c-crypt` submodule

- libxcrypt (`libcrypt.so.2`, `crypt.h`), which upstream's `/opt/fil` package
  ships, lives in its own repo, `fil-c-crypt`, as the `3rd-party/crypt`
  submodule: the light repo holds only what changes regularly. Its root commit
  is upstream's `projects/libxcrypt-<version>` of the base tag.
- `build.sh` builds it as the portion `crypt` (glibc only, after libc++), out
  of its sources in `crypt-build/`, into `pizfix/`, with the options of
  upstream's `optfil/build_opt.sh`; the `/opt/fil` layout copies it from there,
  with `/opt/fil` in its pkg-config and libtool files.
- Like LLVM, only a build folder that builds its clang from source builds it
  (`--nightly`, or a light build with no prebuilt toolchain); a light build
  keeps the prebuilt toolchain's. It initializes the submodule when needed.

### Optional cosmo: the `fil-c-cosmo` submodule

Upstream's third libc flavor, cosmopolitan libc (`projects/yolocosmo`,
`projects/usercosmo`, the `*cosmo*` scripts and `cosmo.txt`; static "actually
portable executables"), is about 36k files; hence the root does not carry it. It
can be pulled in later, only by whoever builds it:

- It lives in its own repo, `~/projects/fil-c-cosmo` (GitHub
  `top-master/fil-c-cosmo`), at upstream's own paths. Its root commit matches
  fil-c-light's root: the same message, author and date, and the cosmo files
  binary-same as in the upstream tag. Any later change to those files is a new
  commit there, never in fil-c-light.
- It mirrors fil-c-light's version tags: each Light version tag (`1.0.0`, ...)
  also tags the fil-c-cosmo commit that goes with it; hence `build.sh` knows
  what to check out from its own version alone.
- fil-c-light pins it as the submodule `3rd-party/libc-cosmo`, marked `update =
  none` in `.gitmodules`; hence no clone or plain (recursive) submodule update
  ever pulls it. Only `./build.sh --cosmo` fetches it (`filc_cosmo_fetch`) and
  checks it out at the tag of Light's own version, then lays its files over the
  build folder at upstream's paths, where upstream's scripts expect them.
- `--cosmo` also needs a `3rd-party/fil-c-llvm/` of upstream 0.686 or later
  (cosmo support in its clang driver and libc++; `build.sh` checks that first)
  and an x86_64 host; upstream builds the aarch64 half of its fat programs
  itself (`COSMOARCHES`).
- A checkout without the GitHub repo can point the submodule at the local one:
  `git config submodule.3rd-party/libc-cosmo.url ~/projects/fil-c-cosmo`
  (`filc_cosmo_fetch` allows git's file transport for that fetch). `git
  submodule deinit` drops that setting again.

### `build.sh`: the build folder and syncing the tree

- Every build runs in the build folder beside the tree, `../build/<tree name>`,
  named after the repo's own folder (`-d <dir>` overrides it), a mirror of the
  tree that upstream's scripts build in unchanged: the read-only
  `3rd-party/fil-c-llvm/` and `filc/` are linked, what upstream writes into is
  copied.
- The mirror never uses `rsync --delete` (build output lives beside the
  sources); hence it removes a file the tree deleted by itself: it keeps the
  list of files it copied (`.filc-mirror.list`) and removes those gone from the
  tree since. A stale copy is not harmless: glibc picks a lingering `.S` over
  the `.c` that replaced it. A build folder older than that list needs its stale
  files (and the objects built from them, found through their `.d` files)
  removed once by hand.
- The tree's own `build/` and `pizfix/`, the toolchain in use, change only once
  the ENTIRE build is done; `--no-sync` leaves them alone even then.
  `--sync[=<regexp>]` also updates the portions whose keyword matches (`clang`,
  `crt`, `unwind`, `osinc`, `yolo`, `pas`, `libc`, `cxx`) right after each
  builds. Its regexp matches the `/opt/fil` portions too (`optfil-yolo` and
  `optfil-libc`; hence `yolo` matches both yolo glibcs), whose early update goes
  to `/opt/fil` under `--install`.
- `--sync=<regexp>` also limits what builds, on every arch: a portion whose
  sources changed since it last built builds only when the regexp matches it
  or `--clean` or `--rebuild` names it; the others keep their last build. A
  portion that never built, or whose output is gone, still builds.
  `--sync-stale` builds the unmatched changed portions as well (they then sync
  only once the entire build is done), and `--no-sync-stale` (the default)
  leaves them out again. `clang` has no changed-sources check of its own,
  hence these apply to the runtime and `/opt/fil` portions.
- The build folder keeps every object; hence a later build is incremental; only
  the very first build in a new build folder compiles LLVM from scratch.
- Flags apply in order; hence a later one overrides an earlier one.

### `build.sh`: no waiting on a running build

A build that runs for hours never holds up work it does not read.

- Edit `build.sh` and its spec while it runs: change a copy in the same
  folder, then rename the copy over the file. The running bash keeps reading
  its old copy, and the next run (or spec run) sees the new one.
- Hold back only a change the running build still reads later, such as a
  sub-repo checkout the build folders link to (`3rd-party/fil-c-llvm/`). Queue
  it as one background task that waits for the build's process to end, then
  runs it.
- Test what the running build already finished instead of waiting for its end:
  compare each package it made (names, links and modes) with upstream's
  package of the same version and arch, and with the one published before,
  whose listing is saved before the run replaces it. Only the expected
  differences may show.

### `build.sh`: what a package holds

- The optfil package also carries GNU `ld` (binutils 2.47, `BINUTILS_VERSION`)
  as `bin/ld.bfd`, hard-linked as `bin/ld`, with binutils' license, as upstream's
  package ships `ld` too; the clang uses the `ld` beside it in `bin/` before the
  one on `PATH`. It is the portion `optfil-ld`:
  - `--nightly`, and `--ld` with any build, build it: a static binary made with
    the host's GCC (the cross GCC for a foreign arch), into `optfil-ld/root/bin`
    of the build folder. `./build.sh --only --ld` builds only it, for each arch
    of `--archs`.
  - Any other build takes it from the previous package of the arch
    (`dist/optfil-<ver>-linux-<arch>.xz`, else the published one), unless the
    build folder has one already; when neither holds one, it builds it, as
    `--nightly` does.
  - `--no-ld` never builds it; a package then ships no `ld` when nothing holds
    one, with a warning. `--only` counts as `--no-ld`, unless `--ld` is given
    too.
  - A cross build gives binutils' build-time tools (bfd's `doc/chew`) the host's
    GCC (`CC_FOR_BUILD`, with `-B/usr/bin/` for the host's linker) and takes
    `--build` from that GCC, since the cross shims rename `uname` and `ld`.

- Every package is a whole toolchain: the clang (`build/bin`,
  `build/lib/clang`), libc++'s headers (`build/include/c++/v1` and
  `build/include/<triple>/c++/v1`, where the driver looks beside its binary),
  and `pizfix/` (runtime, both glibcs, libc++ and libc++abi). Nothing is left
  for the user to add.
- libc++ is the `cxx` portion: a standalone `3rd-party/fil-c-llvm/runtimes`
  build in `cxx-build/`, compiled by that arch's own Fil-C clang after the user
  libc, with `configure_llvm.sh`'s options (glibc flavor). Upstream builds it
  inside its LLVM build (`build_cxx.sh`); filc-light's clang build has no
  runtimes. The default build keeps the prebuilt package's libc++, since its
  sources are the `3rd-party/fil-c-llvm/` repo's, not this tree's.
- glibc's install writes `pizfix/lib/libc.so` (a linker script) with the
  absolute paths of the build folder, which exist on no other machine. The
  scripts must name their libraries bare (`GROUP ( libc.so.6666 ... )`): ld
  finds them through the `-L <pizfix>/lib` the driver passes.
  `filc_relocate_ld_scripts` does it after the user glibc, before libc++, for
  every archive and every fetched package.
- No absolute build path may reach a package. Each kind is found from where
  the binary is, never written in:
  - Both glibcs' compiled-in paths (gconv, locales, catalogs, zoneinfo,
    getconf, the loader's system folders and `ld.so.cache`) are written
    `"=<path from the root>"` by the Makefiles (`binary-root-path` in
    `Makeconfig`). At run time `BINARY_ROOT_PATH()` (in
    `include/libc-symbols.h`) puts the root in place of `=`.
  - The root comes from `projects/binary-root.c`, the one file both glibcs
    include (in `dlfcn/dladdr.c` for libc, `elf/dl-load.c` for the loader).
    It is XD's `QLibraryInfo::binaryPath` logic: `dladdr` on its own
    function, or the loader's own `PT_INTERP` name, then
    `__binary_root (depth)` folders up, cleaned and cached.
  - RUNPATHs become `$ORIGIN`-relative (`filc_relocate_runpaths`).
  - Program interpreters, which must be absolute, are set where a package is
    unpacked or synced (`filc_set_interpreters`).
  - glibc's scripts (`tzselect`, `xtrace`, `memusage`) take their prefix from
    `$0`.
  - A static program (`ldconfig`) has no loader to ask, hence it takes its
    root from `/proc/self/exe`; `sln` names no path of its own.

### `build.sh`: `--clean` and `--rebuild`

- `--clean[=<regexp>]` removes the build output that each portion whose
  keyword matches keeps in the build folder: `clang` the whole LLVM build,
  `crt` `compiler-rt/build`, `unwind` its objects and archive, `yolo`/`libc`
  their glibc build folders, `optfil-yolo`/`optfil-libc` theirs, `pas`
  `libpas/build` (`osinc` keeps none). Installed files in `pizfix/` and
  `optfil-root/` are never removed.
- On its own (or with `--no-build`) it only cleans. With a build flag
  (`--nightly`, `--build`, `--rebuild`) or `--publish` it cleans each portion
  right before that portion builds. `--universal` is not a build flag.
- `--rebuild[=<regexp>]` is `--clean[=<regexp>]` plus a build: the default one,
  or `--nightly` when the regexp matches `clang`.
- Both regexps default to `^.*$` and match the portion keywords (as `--sync`
  does), not file paths.

### `build.sh`: archives and publishing

- Nothing is published unless `--publish` asks (`--no-publish` is the default).
  That default is for people running the script; an AI agent ALWAYS passes
  `--publish` when it runs a build that packs archives, unless a recent prompt
  of the user says not to publish (for this run or until further notice), in
  which case it passes nothing (or `--no-publish`) and says so. A `--nightly`
  build always packs `dist/filc-<platform>.xz` (`--no-xz` skips it); the default
  build packs one only to publish it. Publishing puts it on the latest release
  of the compiler repo: an asset listed by its file name (its label is the file
  name, as GitHub shows a label in place of the name), and the release's name
  and text regenerated from all its assets.
- Only an archive the run itself created, and that passes `xz -t`, is published;
  hence a failed build publishes nothing. A bare `--publish` builds first;
  `--no-build --publish` publishes what `dist/` already holds, or regenerates
  the release page only.
- `--export` packs the tree's toolchain into `dist/` without building or
  publishing (`--export --publish` publishes that export).
- The access token comes from the `git remote` URLs (or
  `FILC_LIGHT_GITHUB_TOKEN`), never from the scripts themselves.
- Fetching the prebuilt toolchain tries the host-specific archive first, then
  the universal one (only the universal one with `--universal`).

### `build.sh`: `--archs` and cross-compiling

- `--archs=<list>` (alias `--arch`) picks the CPU archs to build for. The
  default is the host's arch, detected (never hardcode `x86_64`). `all` means
  every arch Fil-C supports. That is only `x86_64` and `aarch64` (`arm`, `arm64`
  and `armv8` mean aarch64), because Fil-C is 64-bit only: its pass
  (`FilPizlonator.cpp`) stops with "Unknown arch" for any other. `armv7`, `i686`
  and the like are refused, not mapped.
- A foreign arch is cross-compiled in `<build folder>-<arch>`. Its runtime
  needs a host clang with the arch's LLVM target, which a prebuilt clang lacks;
  hence the host's clang is then built from source. It is archived and
  published like the host's arch, but never synced into the tree, whose
  toolchain must run on the host. The host's arch builds first, since the
  foreign ones reuse its clang.
- The cross root comes from the distribution's `-cross` packages (sysroot,
  libstdc++, a cross GCC, binutils), fetched rootless into
  `.filc-light-tools/cross-<arch>`. The yolo glibc builds only with GCC; hence a
  clang-only cross setup is not enough. The cross binutils need their `libbfd`
  from the cross root's `usr/lib/<host multiarch>` on `LD_LIBRARY_PATH` for
  every cross step, not only in the shims: cmake's compiler checks link with
  them (even though LLVM links with lld), and glibc's configure runs the `ld`
  that `gcc -print-prog-name=ld` names, by path.
- compiler-rt checks its warning flags with the C++ compiler and passes them to
  C too; hence a cross compiler-rt must build both C and C++ with clang
  (`CC=clang CXX=clang++`), never the cross GCC for C.
- The foreign runtime is compiled by the host's Fil-C clang, with that arch's
  LLVM target added, aimed at the arch by a `clang.cfg` holding `--target=`.
  That clang must be HARD-LINKED (or copied) into the foreign build folder's
  `build/bin`, never symlinked. The driver takes `pizfix/` from beside the
  binary it runs as, and it resolves a symlink to the host's binary; hence a
  symlinked clang would build against the host's runtime.
- Upstream's scripts run unchanged under PATH shims: `uname`/`arch` name the
  arch, `gcc`/`cc`/`cpp` are the cross GCC, `clang`/`c++` the host clang aimed
  at the arch, and the binutils are the cross ones. `CONFIG_SITE` sets
  `cross_compiling=yes` for glibc's configure, and `BUILD_CC` is the host GCC.
  The kernel headers in `pizfix/os-include` link into the cross root while
  building; the archive links them to the target's own `/usr/include` instead.
- The driver must never source `libpas/common.sh` in its own shell, because it
  sets `ARCH` to the host's. Read `NCPU` from it in a subshell.
- `fix_yolo_glibc.sh` names glibc's loader and the linker scripts' output format
  per arch: `ld-linux-aarch64.so.1` with `elf64-littleaarch64`, against
  `ld-linux-x86-64.so.2` with `elf64-x86-64`.

### Universal build: one toolchain archive for any Linux

The universal build is the Fil-C toolchain archive meant to run on other Linux
distributions, not only on the host that built it. filc-light's `build.sh` makes
it with no extra steps:

    ./build.sh --nightly --universal      # aliases: --static, --general

- What it links statically: the clang driver gets libstdc++ and libgcc folded in
  (`LLVM_STATIC_LINK_CXX_STDLIB=ON`, `-static-libgcc`), so it no longer depends
  on the host's C++ runtime version. glibc stays dynamic on purpose: a fully
  static-glibc clang is impractical (NSS, `dlopen`), and glibc is backward
  compatible. The runtime in `pizfix/` (libpizlo, Fil-C's own libc and libc++)
  ships its own libc, so it never depends on the host's.
- Where it runs: on any Linux whose glibc is at least as new as the newest
  `GLIBC_` symbol version the clang binary needs. `build.sh` prints that floor
  after packing ("clang needs glibc >= X") and puts it in the asset's line of
  the release text, beside "ships its own glibc"; hence it never reads as a
  missing glibc. The floor comes from the BUILD host's glibc; hence for the
  widest reach, build on the oldest distribution it must support (an old-distro
  container, for instance).
- What it costs: switching an existing build between the host-only and the
  universal linkage only re-links clang (cmake reconfigure plus `ninja`), never
  a full LLVM rebuild. The runtime does not depend on how clang links its C++
  runtime; hence its portions are kept as in any build: each one whose sources
  did not change (see "`build.sh`: `--clean` and `--rebuild`").
- What it produces: the same upstream-named packages as any build (see
  "`build.sh`: the libc slice and `/opt/fil`"); the universal linkage does not
  appear in their names.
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

- Pass `--debug` to XD's `build.sh` (`--release` only when asked):

      ./build.sh --memory-safe --debug --filter '<path-regexp>'

  Trust it, without checking Makefiles or a test's `Config:` line (see
  "Build only through `build.sh`" in `platforms/qt.md`): a project made for
  the other variant is cleaned and made again. On Linux a module's debug and
  release builds share one file name in `lib/`, hence a filtered build
  replaces only the libraries it names; rebuild in debug every Fil-C library
  whose asserts the run must check (QtCore, QtNetwork, QtTest, ...).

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
