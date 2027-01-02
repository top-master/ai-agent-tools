# Running Windows binaries with Wine

When a turn needs to **run a Windows binary on this Linux host** -- most often a
cross-compiled `.exe` such as a project's QtTest runner -- use the Wine image in
this folder. Wine is a Win32 **compatibility layer** (it runs Windows PE
binaries natively on the host CPU), **not an emulator**, so no Windows VM is
needed and there is nothing to boot.

Two scripts, both driven by `$DOCKER` (default `docker`; set
`DOCKER="sudo docker"` if your user needs sudo to reach the daemon):

- **`wine.sh`** -- builds the image (the only script that builds). Named `wine.sh`
  (not `build.sh`) so it never collides with a project's own `build.sh`, e.g.
  XD's framework builder that run-xd.sh drives inside the image.
- **`run.sh`** -- runs a Windows `.exe` under Wine, forwarding whatever host
  paths it needs.

## Files the scripts and containers write belong to you

Everything `run.sh` and `run-xd.sh` create, on the host or from inside a
container, belongs to the user who ran them, never root, even under `sudo`:

- The containers run as that user through Docker's `--user <uid>:<gid>`, the
  API that decides who owns the files a container writes into a mounted
  (forwarded) dir. Under `sudo`, the scripts take the real user from
  `SUDO_UID`/`SUDO_GID` instead of root's own ids.
- A dir the scripts make on the host first (the build dir, the `.prl` backup
  dir, an `--extract` destination) is handed to that user too, and a
  `--no-docker` build runs as that user.
- Every bind-mount source must exist before `docker run`: the Docker daemon
  creates a missing one itself, owned by root, whatever `--user` says. So
  `run.sh` stops with an error when the `--run` exe or a `--forward` path is
  not there yet; build a test before running it.
- Why it matters: a build dir that ends up root-owned (as an old `build/xd-win`
  once did) can no longer be written by a later run as that user, which then
  fails with "Permission denied". Do not work around such a dir; delete it (or
  hand it back with `chown`), then rerun.
- A new script in this folder that runs a container or creates a dir must keep
  the same rule.

## wine.sh -- build once, then reuse

```
./wine.sh            # build if missing, else reuse   -> agent-tools:wine
./wine.sh --mingw    # same, with the MinGW compiler   -> agent-tools:wine-mingw
./wine.sh --mingw --php  # add PHP and common extensions to the selected image
./wine.sh --mingw --filc # make Fil-C-Light available
./wine.sh --install=<package> # add an operating-system package; repeatable
./wine.sh --name=<image> # use a different image name
./wine.sh --export   # build if missing, then archive it (docker export|bzip2)
./wine.sh --force    # rebuild even if it already exists
./wine.sh --delete   # remove the image (CLEANUP ONLY -- see below)

# MinGW arch (with --mingw; both installed by default). Each arch is ~0.4-0.5 GB:
./wine.sh --mingw --force --no-32bit   # 64-bit MinGW only (drop i686/x86)
./wine.sh --mingw --force --no-64bit   # 32-bit MinGW only (drop x86-64)
```

**Build it once and keep reusing it.** With no flags `wine.sh` builds the image
only if it is not already present, so agents should build once and then just
run. `--delete` exists for cleanup but is **not part of the normal flow** --
leave it uncalled so the one image stays cached.

`--mingw` makes **anything MinGW-related optional**: without it you get a small,
run-only image (`debian:12-slim` + 32-bit Wine + Xvfb); with it the image also
carries `g++-mingw-w64` + `make`/`cmake` so you can *cross-compile* the Windows
binary in the same image before running it. Build the `--mingw` variant only
when you actually need to compile; use plain `agent-tools:wine` to just run a
`.exe` someone already produced.

Use the default image name. AI agents must not pass `--name` unless they have
confirmed that enough disk and other resources exist to retain both images.
`--php` adds PHP and common extensions. `--install` adds each named package;
it does not add Qt or XD automatically. Adding packages rebuilds the selected
image while preserving its recorded PHP and package selections.

`--filc` makes Fil-C-Light available to the Wine container. When the image's
Linux architecture matches the host, `run.sh --filc` and `run-xd.sh --filc`
mount the host `/opt/fil` read-only. If it is missing, the scripts reuse a valid
`~/projects/fil-c-light` checkout or clone it there, then run its
`build.sh --no-build --install` to install the published package. An existing
directory that is not that checkout is left untouched and stops the run. For a
different image architecture,
`wine.sh --filc` installs the matching published Fil-C-Light package into the
image, and the runners use that installation. This comparison concerns the
Linux image architecture, independently of the Windows MinGW target.

For a manual reinstall, `~/projects/fil-c-light/build.sh --no-build --install`
already removes its own unpacked staging files after a successful install.
It copies over `/opt/fil` without emptying it, so unrelated existing files stay.
If a test mounts a separate temporary directory at `/opt/fil`, the test owns
that directory and must unmount it and remove its root-owned contents as root.

`run-xd.sh --filc` prepares the selected image automatically. For `run.sh`,
prepare it first with `wine.sh --filc`. Set `FILC_LIGHT_RELEASE_URL` when the
published package must be fetched from another release mirror. Set
`FILC_LIGHT_VERSION` to select another published Fil-C upstream version.

**MinGW arch: `--no-32bit` / `--no-64bit` (aliases below).** With `--mingw`, both
the 64-bit (`x86_64-w64-mingw32-`) and 32-bit (`i686-w64-mingw32-`) cross
compilers are installed, and each is roughly **0.4-0.5 GB** of the image. Drop
the arch you will not *compile* for:

- `--no-32bit` (aliases `--no-i686`, `--no-x86`) -- keep 64-bit only.
- `--no-64bit` (aliases `--no-x86-64`) -- keep 32-bit only.
- Dropping both is refused.

When and why to pass them: pass **nothing** for a general image that can compile
either arch. Pass `--no-32bit` when the target is 64-bit Windows (the common
case, e.g. XD's default cross-build) to save ~0.4-0.5 GB; pass `--no-64bit` only
when a task explicitly needs a **32-bit** Windows binary. This is **compiler
only** -- 32-bit `.exe` still *run* under Wine (`wine32:i386`) no matter which
MinGW arch is present -- so the choice is purely about what you will cross-build,
never about what you can run. The drops take effect on a build, so pair them with
`--force` (or a missing image) to actually reshape a cached one; the tag stays
`agent-tools:wine-mingw`, so remember which arch(es) the current image holds.

`--export[=<dir>]` archives the image with `docker export | bzip2` (same idea as
xkalq-server's image scripts) to `<dir>` (default `~/projects/docker-images`), so
it survives even if the base image or apt packages disappear; reload with
`bunzip2 -c <file> | docker import - agent-tools:wine`.

## Watching a build in progress

Image builds take minutes and are usually launched in the background. Verify the
build **actually finished** before trusting it, or you will debug a phantom. The
three traps below each wasted a full cycle here; do not repeat them.

**Trust the tag line, not the launcher's exit code.** A `docker build` layer is
committed to the tagged image only when the whole build succeeds; until then the
tag still points at the *previous* image. So if you launch the build detached
(`... &`, or any background runner) the launcher returns 0 immediately while the
real build runs on. Inspecting the image in that window reads the **old** layers:
here, `g++` looked "still missing" right after a "completed" notification purely
because the build had not committed yet. The reliable done-signal is the tag
line in the build log:

    grep -c 'Successfully tagged agent-tools:wine-mingw' <build.log>   # 1 == done

Watch for it (and for failure) instead of polling the image:

    while :; do
      grep -q 'Successfully tagged agent-tools:wine-mingw' log && { echo done; break; }
      grep -qE '^E: |Unable to locate package|non-zero code' log && { echo FAIL; break; }
      pgrep -f 'docker build' >/dev/null || { echo 'proc gone'; break; }
      sleep 10
    done

Only **after** the tag line appears, inspect the result in a throwaway container:

    docker run --rm agent-tools:wine-mingw sh -c \
      'for c in gcc g++ x86_64-w64-mingw32-g++; do command -v "$c" || echo "$c MISSING"; done'

**`sudo` may cover only `docker`, so wrappers silently no-op.** If the NOPASSWD
rule is scoped to the `docker` binary, then `sudo wine.sh` and
`sudo env VAR=1 docker build ...` both need a password, fail with
`sudo: a terminal is required to authenticate`, and (backgrounded) leave an
**empty log** that looks like a build that produced no output. Run
`sudo docker build ...` **directly** so the permitted binary is the one invoked;
set build-time env through Docker (`--build-arg`, or a `FROM`-level `ARG`), not a
`sudo env` prefix.

**`--force` is not `--no-cache`.** `wine.sh --force` only skips the "image
already exists, reuse it" shortcut; it still runs `docker build`, which reuses
cached layers. Editing a `RUN apt-get install ...` line normally invalidates that
layer on its own, but if a rebuild still shows old packages, force the layer with
a direct `docker build --no-cache ...`.

## run-xd.sh -- cross-build the whole XD framework for win32

`run-xd.sh` is a thin front-end to XD's own `build.sh` that captures the entire
Windows cross-build recipe, so it is one call instead of a hand-assembled
`docker run`:

```
DOCKER="sudo docker" ./run-xd.sh                     # build IF NOT already complete (64-bit default)
DOCKER="sudo docker" ./run-xd.sh --watch             # build + block for the verdict
DOCKER="sudo docker" ./run-xd.sh --watch --no-64bit  # 32-bit build instead
DOCKER="sudo docker" ./run-xd.sh --no-build          # just report build status, never build
DOCKER="sudo docker" ./run-xd.sh --build             # build even if complete (pick up source edits)
./run-xd.sh --project ~/p/app.pro --no-cross-compile --no-docker  # build that project natively, on the host
./run-xd.sh --to ./todo --extract .qmake.save_space  # copy build-dir file(s) out; no build
# ./run-xd.sh [--no-build|--build] [--watch] [--test [sub]|--test-only|--test-all] [--project <pro>] \
#             [--no-cross-compile] [--no-docker] [--no-32bit|--no-64bit] [--release|--release-only] \
#             [--to <dir>] [--extract <pat>]... [--cross=<prefix>] [--image=<img>] [--xd=<dir>] [-- <extra build args>]
```

- **`--no-cross-compile` builds for the HOST (linux)** with the native toolchain
  instead of cross-compiling to win32: no wine, no header shim, no `--save-space`,
  and any tests run their binaries directly. **`--no-docker` runs the very same
  shared build on the host** instead of inside the image (no bind mounts). The two
  are orthogonal -- cross-in-docker (default), cross-on-host (needs host
  mingw+wine), native-in-docker, native-on-host all compose. A `--project` that
  lives *inside* XD (e.g. its vendored openssl) is shadow-built *outside* XD, since
  XD's mkspecs `error()` on an in-tree build dir.
- **The cross toolchain is clang by default** (`--gcc` for gcc-mingw). clang
  accepts the MSVC `__try`/`__except` SEH that gcc-mingw rejects. The image keeps
  the `${triple}-gcc`/`-g++` names XD's mkspec calls but makes them wrappers that
  dispatch to clang (default) or real gcc via `$XD_MINGW_TOOLCHAIN`; `run-xd.sh
  --gcc` sets that for the run. Build the toolchain default into the image with
  `wine.sh --gcc` (a clang image still carries gcc for its sysroot + runtime).

What it folds in (all of it easy to get wrong by hand):

- **Arch defaults to 64-bit.** Unlike `wine.sh` (which installs both MinGW
  arches), `run-xd.sh` targets exactly one and defaults to 64-bit, deriving
  `--cross=x86_64-w64-mingw32-`. Pass **`--no-64bit`** (alias `--no-x86-64`) only
  when the task needs a **32-bit** Windows build; that switches the prefix to
  `i686-w64-mingw32-`. `--no-32bit` (aliases `--no-i686`/`--no-x86`) is the
  explicit default. If the image is missing, run-xd.sh builds it forwarding the
  matching drop (so `--no-64bit` here builds a 32-bit-only image, and the default
  builds a 64-bit-only one) -- see wine.sh's arch flags above.
- **CROSS_COMPILE as a qmake property.** It runs `qmake -set CROSS_COMPILE
  <prefix>` in the same container before XD's `build.sh`, the only channel that
  reaches sub-projects under `qmake -r`. A command-line or env assignment hits
  the top project only, and the sub-makefiles fall back to the native
  `gcc`/`g++`/`windres`.
- **`--save-space`** is always passed (a full framework build is large).
- **Build debug only, unless the user explicitly asks for release.** Only a
  debug build checks `Q_ASSERT`, so builds and test runs here are debug by
  default. Pass neither `--release` nor `--release-only` unless the user's
  request names a release build. XD's win32 spec forces
  `CONFIG+=debug_and_release`, so a plain build makes *both* variants (double
  the work) and links tests against the release libraries. run-xd.sh strips
  that by default and builds debug only, passing the single-variant `CONFIG`
  with XD's `no_debug_and_release` flag, without which `qt_module.prf` adds
  the dual config back (see "Build debug first" in `platforms/qt.md`).
  When the user asks for release: pass **`--release`** to restore
  `debug_and_release` and build *both* variants (e.g. a shippable release
  alongside a debug); pass **`--release-only`** for just the optimized
  release build and no debug. `--release-only` also flips *XD's* build.sh --
  the framework builder run in-container (`~/projects/xd/build.sh`), NOT the
  image `build.sh` in this dir, which has no such flag -- to `--release`, so it
  and qmake agree on the variant.
- **Check that a build really is debug before trusting a test run.** A
  project's build dir holds a single `Makefile` (no `Makefile.Debug` and/or
  `Makefile.Release`) whose `# Command:` line shows `CONFIG+=no_debug_and_release ... CONFIG+=debug`,
  and a test `.exe` imports the debug DLLs (`Qt5CoredE.dll`, not
  `Qt5CoreE.dll`; check with `strings -a <exe> | grep -i '^Qt5.*\.dll'`). A
  build dir made before the mode switch keeps its old Makefiles (`--rebuild`
  alone only cleans and rebuilds), so after changing mode pass XD build.sh's
  `--qmake` together with `--rebuild=<regexp>` for the projects to rebuild,
  which re-runs qmake on them first.
- **Single-platform lib/bin.** `xd/lib` and `xd/bin` hold one platform at a time
  (qmake is the cross-platform exception). A leftover native `.prl` makes the
  win32 link pull a Unix input -- the native `.so` ("file in wrong format") or
  `-lGL` (no such lib on MinGW) -- so any `.prl` whose `QMAKE_PRL_CONFIG` names a
  foreign platform (linux/unix/macx/...) is moved aside first, reversibly, into
  `lib/.native-prl-backup`.
- **Forwards only XD** (and its out-of-source build dir), not the sibling
  projects.
- **Builds only if needed (default).** With no build flag, run-xd.sh first checks
  whether every target recorded in `.qmake.save_space` is present (they survive
  `--save-space`'s object wipe); if so it prints "already complete" and does
  nothing. **`--no-build`** reports that status and never builds. **`--build`**
  builds unconditionally -- use it to pick up source edits on an
  otherwise-complete tree (XD's `build.sh --save-space` still only recompiles what
  actually changed). **`--watch`** forces a build and blocks until it settles,
  then prints the failing module + error tail or a one-line success summary. No
  separate watcher is needed, and because XD's `build.sh` can exit 0 on a make
  failure, the verdict comes from the make log, not the exit code.
- **`--to <dir>` / `--extract <pat>`: pull files out of the build dir, no build.**
  `--extract` copies build-dir file(s) matching `<pat>` to the current `--to`
  destination (relative structure preserved), prints each full path, and exits
  without building. `<pat>` is a glob by default (`**` crosses directories, e.g.
  `**/*.log`), an ERE regexp when it starts with `^` (matched against
  build-dir-relative paths, e.g. `^.*\.o$`), or a literal path -- all resolved
  against the build dir, though an absolute path is used as-is. `--to` merely sets
  the destination register: it is position-independent and repeatable, so several
  `--extract` on one line can each land in whichever `--to` preceded them (and the
  value is there for future actions to reuse).

If the image is missing, run-xd.sh builds it on demand (via `wine.sh --mingw`
with the arch drop). Either way the image carries native `g++`, since the host
tools build native (see host_build below).

## test-xd-network.sh -- verify a shared-openssl change still builds on linux

`test-xd-network.sh` is a thin wrapper around `run-xd.sh` for the specific case of
changing XD's *vendored openssl* (a submodule shared with, and pinned in, other
repos like vpnbackend): after making it cross-compile for win32, prove the same
sources still build for LINUX.

```
DOCKER="sudo docker" ./test-xd-network.sh            # build XD's openssl module NATIVELY, on the host
./test-xd-network.sh --cross-compile                 # instead build it for win32 (still on the host)
./test-xd-network.sh --restore                        # put the backed-up win32 artifacts back
```

- It builds XD's openssl module (`src/3rdparty/openssl-1.1.1w/openssl.pro`,
  which is libeay32 + ssleay32 -- every crypto/ssl source, so it fully exercises
  the openssl `.pri` changes; the network module only *links* these).
- It forwards `--no-cross-compile` **and** `--no-docker` to run-xd.sh (native, on
  the host, no `--save-space`). Passing `--cross-compile` to *this* script forwards
  `--cross-compile` instead (win32); `--no-docker` is always forwarded. Other args
  pass straight through.
- A native build can overwrite XD's win32 artifacts, so before one it hardlink-
  backs-up whatever XD's git ignore-list names (bin, lib, plugins, mkspecs, ...)
  except `todo` (near-zero space; the build replaces files rather than editing in
  place). `--restore` puts them back once the openssl work is done.

## run.sh -- nothing is hardcoded

```
./run.sh --run=<abs/path.exe> [--forward=<path>]... [--mingw] [--auth] [-- <args to the exe>]
#         -r=<exe>              -f=<path>
```

- **`--run` / `-r`** -- the `.exe` to run. Given as an argument so **no exe path
  is baked in** (e.g. a project's `project_tests.exe`).
- **`--forward` / `-f`** -- a host path to **forward** (bind-mount) into the
  container at the *same* absolute path, so nothing is copied and no path is
  hardcoded. Repeatable. Every forwarded **directory** is added to Wine's
  `WINEPATH` (its DLL search path), which is exactly how you make a framework's
  runtime DLLs available -- see the XD example below.
- **`--mingw`** -- run inside the `wine-mingw` image (needed when the run step
  also compiles, or when the exe was built with MinGW). It also puts that
  image's MinGW runtime DLLs (`libstdc++-6.dll`, `libgcc_s_seh-1.dll`,
  `libwinpthread-1.dll`) on `WINEPATH`, just like the toolchain's `bin` dir on
  `PATH` does on a Windows machine, so a MinGW-built exe needs no copies of
  them. Plain runs use `wine`.
- **`--php`** -- require PHP in the selected image before starting the binary.
- **`--filc`** -- make Fil-C-Light available as described above.
- **`--name=<image>`** -- select a different image; the resource rule above applies.
- **`--env=NAME=VALUE`** -- pass an environment variable to the container.
- **`--auth`** -- runs the exe under `xvfb-run`, a virtual display (it needs the
  image's `xauth`), so GUI-touching QtTest binaries work headlessly. Leave it
  off for a console-only test: the exe then runs straight under `wine`.
- **`--ipv6`** builds and loads the IPv6 bridge for the Wine process.
  Pass `--no-ipv6` to disable it.
  The bridge synthesizes addresses in `64:ff9b::/96` from public IPv4 DNS
  results. It translates connections to those addresses into IPv4-mapped
  connections. Other IPv6 addresses use the system's normal routes. The
  bridge operates at the socket API and does not forward raw IPv6 packets.

## Forwarding XD (or any Qt) -- and when it's even needed

A Windows Qt/XD binary needs its Qt DLLs at run time. Rather than copy them,
**forward the framework's built dirs** so Wine finds them:

```
./run.sh --run=/abs/build/project_tests.exe \
         --forward="$(xd/build.sh --get=bin-dir)" \
         --forward="$(xd/build.sh --get=lib-dir)"
```

Forward XD for its Qt libraries and tools; do not install `qtbase5-dev` into the
Wine image merely to supply a Qt dependency that the forwarded XD provides.

`xd/build.sh --get=bin-dir|lib-dir|build-dir` prints the path and exits without
building, so you never hardcode where XD lives. Forwarding `bin/` + `lib/` puts
XD's DLLs on `WINEPATH`.

**Whether a forward is needed at all depends on whether the target actually uses
Qt/XD.** Before forwarding, read `~/AGENT-tools/platforms/qt.md`, section
[**Usage detection**](../../platforms/qt.md#usage-detection): it explains how to
detect Qt-and/or-XD usage (so you know whether XD must be forwarded), and points
on to the Qt-vs-XD difference (we prefer XD-style code whenever possible). A
plain Win32 binary that links no Qt needs no `--forward` at all.

## Worked example: run vpnbackend's client-windows QtTest suite

`client-windows` is a `.pro`-based Qt/XD project (`client-windows/test/test.pro`,
QtTest via `QTestRunner`). This is the general recipe for running a **`.pro`
project's Windows tests** -- client-windows is used only so no detail is skipped.

1. **Detect usage.** Per qt.md#usage-detection, client-windows is XD-based (its
   `.qmake.conf` does `load(extras)` and the code uses `QT_HAS_XD`). So XD **must
   be forwarded** and, to *build*, XD itself must exist as a **MinGW-Windows**
   build (a Linux XD only provides `qmake`, not Windows Qt libs).

2. **Build the toolchain image** (once):

   ```
   ~/AGENT-tools/docker/wine/wine.sh --mingw
   ```

3. **Cross-compile the tests** against a MinGW XD, out-of-source, e.g.:

   ```
   xd_bin="$(~/projects/xd/build.sh --get=bin-dir)"     # qmake (no rebuild)
   # inside the wine-mingw image, with XD + the repo forwarded:
   qmake -spec win32-g++ .../client-windows/test/test.pro \
         QMAKE_CXX=x86_64-w64-mingw32-g++ ...            # -> project_tests.exe
   ```

   (The MinGW XD/Qt build is the heavy prerequisite; a Linux XD cannot link a
   Windows binary.)

4. **Run the tests under Wine**, forwarding XD's DLL dirs:

   ```
   ~/AGENT-tools/docker/wine/run.sh \
       --run=/abs/build/client-windows/test/project_tests.exe \
       --forward="$(~/projects/xd/build.sh --get=bin-dir)" \
       --forward="$(~/projects/xd/build.sh --get=lib-dir)" \
       -- -o -,txt          # QtTest args: print results to stdout
   ```

   Wine executes the QtTest binary on Linux and prints PASS/FAIL -- no Windows
   machine or emulator involved. The same `--forward XD + --run the .exe` shape
   works for any XD/Qt `.pro` project; forward whatever DLL dirs that project's
   framework was built into.

## Xray: VLESS REALITY

Build the Wine image with PHP and the local fixture's dependencies:

```sh
./wine.sh --mingw --php --install=mariadb-server --install=mariadb-client \
  --install=curl --install=python3 --install=unzip --install=openssl
```

Build XD for Windows and the native server SyncTool. Prepare the web
repository's dependencies and `server-xray/.env`, as for the Android fixture.
Run the main Windows test executable with the REALITY case enabled:

```sh
./run-reality.sh
./run-reality.sh --real 127.0.0.1
```

`--client=<path>` selects a client checkout; `CLIENT_WINDOWS_DIR` supplies its
default. `--real`, also spelled `--server`, checks the IP reported by
`psip.me`. Without it the test compares `example.com` through the local server
and directly after it stops. Set `SYNCTOOL_BIN` to use another native SyncTool,
or `XRAY_BIN` to forward an existing Linux Xray executable.

`--ipv6` and `--no-ipv6` select the IPv6 bridge for the test runner.

The REALITY case uses a SoftEther session and a packet adapter in the test
process. Wine does not provide the Windows VPN network driver, so it does not
validate driver installation or Windows network routing.

## host_build: build tools run native, never under Wine

When a tree cross-compiles for Windows and its tests run under Wine, the
build-time tools (`moc`, `rcc`, `uic`, and the `qmake` bootstrap) are still built
with the **native host compiler** and run **natively**, not cross-compiled and
not run under Wine. Qt marks them `CONFIG += host_build` for exactly this reason.
This is not an inconsistency with cross-running the tests; the two are different
categories.

**A code generator is not a deliverable.** `moc`, `rcc`, `uic`, and `qmake` are
not part of what ships. They run *during* the build to produce input for the
compile step:

- `moc header.h` emits `moc_header.cpp` (plain, platform-neutral C++),
- `uic form.ui` emits `ui_form.h`,
- `rcc res.qrc` emits `qrc_res.cpp`,
- `qmake` reads `.pro` files and writes the Makefiles that drive the
  cross-compiler.

The output is identical regardless of which OS the tool itself runs on:
`moc_header.cpp` is the same bytes whether `moc` was a Linux ELF or a Windows PE.
So where these tools run has zero effect on the target artifact, which is why
they build native (`host_build`).

The app and its **tests are the opposite category**: they *are* the target
deliverable, so they cross-build and cross-run under Wine to verify the shipped
thing behaves on the target. The result is the normal two-toolchain model: a
native toolchain for tools, a cross toolchain for artifacts. Every cross-compile
stack works this way (`protoc` runs native while cross-compiling protobuf; the
cross-`gcc` is itself a native host binary).

Consequences worth stating explicitly:

- **Do not cross-run a generator like `moc` under Wine.** Building `moc.exe` and
  running it under Wine on every invocation pays Wine startup and Windows-runtime
  cost hundreds or thousands of times per build, adds path-translation fragility
  (Wine's `Z:\` vs Unix paths), and yields byte-for-byte the same generated C++.
  Strictly slower and more brittle for no correctness gain.
- **A tool is callable because it is `host_build`.** It becomes a native binary
  and the generated Makefile runs `./moc` directly. That is the whole purpose of
  `host_build`: a directly runnable tool with no emulator in the loop.
- **A bootstrap dependency is a host dependency.** The bootstrap is the
  hand-written-Makefile build of `qmake` (plus minimal corelib) with the native
  compiler, so a `qmake` exists to build everything else. Anything that "depends
  on bootstrap" depends on the **host** `qmake` existing first. The bootstrap
  `qmake` cannot be cross-compiled and then used to drive the build: `qmake` has
  to execute on the host, read the host filesystem, and spawn the cross-compiler.
  Running `qmake.exe` under Wine to emit Makefiles that then invoke a Linux
  cross-`gcc` is a path-translation nightmare for zero benefit, so the dependency
  is satisfied by the native `host_build` binary.

**The one case where cross-building a tool like `moc` is legitimate** is when the
tool itself is a *deliverable*, for example shipping a target SDK so someone
developing natively on Windows has `moc.exe`. Then the tool is built **twice**:
once `host_build` (used to build *this* tree) and once for the target (shipped in
the SDK). That is "in addition to," never "instead of," the host tool, and it is
never the copy that drives the current build.
