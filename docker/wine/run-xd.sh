#!/bin/sh
# run-xd.sh -- cross-build the whole XD framework for Windows (win32) inside the
# agent-tools:wine-mingw image, capturing the full recipe an agent would
# otherwise reassemble by hand. POSIX sh (macOS /bin/sh) clean: no bashisms.
#
# It is a thin front-end to XD's own build.sh; everything Windows/MinGW specific
# that lives *outside* build.sh is handled here, in one call:
#
#   1. xd/lib and xd/bin hold a single platform at a time (qmake is the only
#      cross-platform exception). A leftover native, .so-targeting .prl makes the
#      win32 link resolve the native .so ("file in wrong format"), so any such
#      .prl is moved aside (reversibly, into lib/.native-prl-backup) first.
#   2. build.sh --cross-compile --save-space runs in the image with CROSS_COMPILE
#      passed as a qmake PROPERTY -- the only channel that reaches sub-projects
#      under qmake -r (a command-line or env assignment hits the top project
#      only, and the sub-makefiles fall back to the native gcc/g++/windres).
#   3. Only XD (and its out-of-source build dir) is forwarded, not the sibling
#      projects.
#   4. With --watch it blocks until the build settles, then prints the failing
#      module and its error tail, or a one-line success summary -- so no separate
#      watcher process is needed. (build.sh can exit 0 even on a make failure, so
#      the verdict comes from scanning the make log, not the exit code.)
#
# Usage:
#   run-xd.sh [--no-build|--build] [--watch] [--test [sub]|--test-only|--test-all] \
#             [--project <pro>] [--no-cross-compile] [--no-docker] [--gcc] \
#             [--no-32bit|--no-64bit] \
#             [--release|--release-only] [--to <dir>] [--extract <file>]... \
#             [--cross=<prefix>] [--image=<img>] [--xd=<dir>] \
#             [--filc] \
#             [-- <build.sh args> [-- <make args>]]
#
#   --no-cross-compile builds for the HOST (linux) with the native toolchain
#   instead of cross-compiling to win32 -- no wine, no header shim, no --save-space,
#   and tests run their binaries directly. --no-docker runs the very same build on
#   the host instead of inside the image (no bind mounts needed). The two are
#   orthogonal: cross-in-docker (default), cross-on-host (needs host mingw+wine),
#   native-in-docker, or native-on-host are all valid combinations.
#
#   The cross toolchain defaults to CLANG (the image's default) -- it accepts the
#   MSVC __try/__except SEH that gcc-mingw rejects. --gcc (alias --GCC) switches the
#   in-image ${triple}-gcc/-g++ wrappers to the real gcc-mingw for that run.
#
#   --test runs tests under wine (headless, via `make check` with TESTRUNNER=wine
#   and WINEPATH pointed at the framework DLLs). Without --project it builds XD
#   and runs XD's tests/auto suite. --test <sub> targets a project-root-relative
#   test .pro/dir; --test-all runs every .pro whose QT contains testlib; with no
#   sub-path a subdirs project uses its top-level `make check`, else tests/tests.pro
#   then test/test.pro. --test-only shares --test's logic but skips non-test build
#   work.
#
#   --project <pro> builds/tests that project instead of XD (XD assumed already
#   built and forwarded, so its Windows Qt DLLs link + load); everything --build
#   and --test then act on that project. XD stays the default when --project is
#   absent.
#
#   By DEFAULT run-xd.sh builds ONLY IF the build is not already complete: it
#   checks whether every target recorded in the .qmake.save_space marker is
#   present and, if so, prints "already complete" and exits; otherwise it builds.
#     --no-build  only report that status, never build.
#     --build     build unconditionally (XD's build.sh then decides what to
#                 recompile) -- useful to pick up source edits on a complete tree.
#     --watch     force a build and block until it settles, reporting the failing
#                 module + tail or a one-line success summary.
#   --extract (below) is always pure utility -- it never builds.
#
#   --extract <file> copies a file out of the build dir (its default prefix, so a
#   relative <file> resolves against BUILD_DIR; an absolute path is used as-is) to
#   the current --to destination, prints the full path, and exits WITHOUT building.
#   --to <dir> just sets the destination register -- position-independent and
#   repeatable, so several --extract can each land in a different --to given
#   earlier on the same command line (and future actions can reuse the value).
#   E.g.:  run-xd.sh --to ./todo --extract .qmake.save_space
#
#   Target arch defaults to 64-bit (x86_64-w64-mingw32-). Pass --no-64bit (alias
#   --no-x86-64) to build 32-bit instead (i686-w64-mingw32-); --no-32bit (aliases
#   --no-i686/--no-x86) is the explicit default. wine.sh (the image builder in
#   this dir) installs BOTH MinGW arches; run-xd.sh targets exactly one, so if it
#   has to build the image (missing) it forwards the matching drop, giving an
#   image with only that arch.
#   --cross=<prefix> overrides the derived prefix.
#
#   Build mode defaults to DEBUG ONLY (debug_and_release turned off) so a build
#   is half the work. Pass --release to restore debug_and_release (build BOTH the
#   debug and release variants), or --release-only to build just the release one.
#
# Env: XD_DIR (default $HOME/projects/xd), XD_BUILD_DIR, DOCKER (default docker;
#      set DOCKER="sudo docker" if your user needs sudo to reach the daemon).

set -eu

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
XD_DIR=${XD_DIR:-$HOME/projects/xd}
prefix=          # empty -> derived from $arch below unless --cross overrides it
arch=64          # 64|32; default 64-bit (the --no-32bit case)
mode=debug       # debug|both|release; default debug-only (debug_and_release off)
image=agent-tools:wine-mingw
watch=0
cross=1          # --no-cross-compile: build for the host (linux), not win32
nodocker=0       # --no-docker: run the SAME shared build on the host, not the image
with_filc=0
mingw_tc=        # --gcc/--clang: cross toolchain; empty = the image's baked default
nobuild=0        # --no-build: only report build status, never build
forcebuild=0     # --build: build even if already complete (build.sh decides rebuilds)
testmode=0       # --test / --test-only / --test-all: run tests (under wine)
testonly=0       # --test-only: skip non-test build work, just build+run the tests
testall=0        # --test-all: run every .pro whose QT contains testlib
testsub=         # optional project-root-relative sub-path given after --test
project=         # --project <pro>: build/test this project instead of XD
project_set=0
# The extra build.sh args, each quoted for the shell, since every use pastes
# them into a script a shell parses again (`sh -c`, the container script); so an
# argument with a space, `(`, `|`, or a quote reaches build.sh as one argument.
extra=
extra_make=
shell_quote() {
    printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"
}

# Whatever this script and its containers create belongs to the invoking user,
# also under sudo, where SUDO_UID and SUDO_GID name that user; the containers
# run as that user (docker --user), and a dir made here on the host is handed to
# that user too. Else a build dir made under sudo ends up root-owned, and no
# later run as that user can write to it.
owner_uid=${SUDO_UID:-$(id -u)}
owner_gid=${SUDO_GID:-$(id -g)}

# mkdir_owned <dir>: mkdir -p <dir>, handing every dir it creates to the
# invoking user (only root needs to; anyone else creates them as themselves).
mkdir_owned() {
    _mo_new=
    _mo_dir=$1
    while [ ! -e "$_mo_dir" ]; do
        _mo_new=$_mo_dir
        _mo_dir=$(dirname "$_mo_dir")
    done
    mkdir -p "$1" || return
    if [ -n "$_mo_new" ] && [ "$(id -u)" -eq 0 ]; then
        chown -R "$owner_uid:$owner_gid" "$_mo_new"
    fi
}

# as_owner <command...>: runs <command> as the invoking user (see owner_uid),
# for the --no-docker runs on the host.
as_owner() {
    if [ "$(id -u)" -eq 0 ] && [ "$owner_uid" -ne 0 ]; then
        sudo -E -u "#$owner_uid" -g "#$owner_gid" "$@"
    else
        "$@"
    fi
}
dest=.           # --extract destination register; --to sets it (repeatable,
                 # order-free): each --extract uses the value current at its spot.
extracts=        # accumulated "<dest><TAB><file>" records to copy from BUILD_DIR
NL='
'
TAB=$(printf '\t')

# --debug / --view: the interactive debug console lives in debug-xd.sh (a sibling
# that calls back into this script for the build + wine-env parts). Hand the whole
# invocation off before the option loop so run-xd.sh itself stays free of the
# console logic. debug-xd.sh re-invokes run-xd.sh WITHOUT --debug (it drives the
# debug run via the XD_DEBUG_CMD hook instead), so this never recurses.
for _a in "$@"; do
    case "$_a" in
        --) break ;;
        --debug|--debug=*|--view=*)
            exec "$SCRIPT_DIR/debug-xd.sh" "$@" ;;
    esac
done

while [ $# -gt 0 ]; do
    case "$1" in
        --build)     forcebuild=1 ;;
        --no-build)  nobuild=1 ;;
        --watch)     watch=1 ;;
        # --test [sub-path]: build, then run tests under wine. An optional next
        # token that is not a flag is a project-root-relative sub-path to the
        # test .pro/dir. --test-only skips non-test build work; --test-all runs
        # every .pro whose QT contains testlib.
        --test)      testmode=1
                     case "${2:-}" in ''|-*) : ;; *) testsub=$2; shift ;; esac ;;
        --test=*)    testmode=1; testsub=${1#*=} ;;
        --test-only) testmode=1; testonly=1 ;;
        --test-all)  testmode=1; testall=1 ;;
        # --project <pro>: target another project (built/tested against the
        # already-built, forwarded XD) instead of XD itself.
        --project)   shift; project=${1:-}; project_set=1 ;;
        --project=*) project=${1#*=}; project_set=1 ;;
        # Orthogonal target/host switches. --no-cross-compile builds for the host
        # (linux) instead of win32; --no-docker runs the same shared build on the
        # host instead of inside the image. Either may be used without the other.
        --cross-compile)     cross=1 ;;
        --no-cross-compile)  cross=0 ;;
        --docker)            nodocker=0 ;;
        --no-docker)         nodocker=1 ;;
        --filc)              with_filc=1 ;;
        # Cross toolchain: the image defaults to clang (does MSVC SEH); --gcc picks
        # the gcc-mingw toolchain (the clang image carries both, dispatched by
        # $XD_MINGW_TOOLCHAIN, which the image's ${triple}-gcc/-g++ wrappers read).
        --gcc|--GCC)         mingw_tc=gcc ;;
        --clang|--CLANG)     mingw_tc=clang ;;
        --no-32bit|--no-i686|--no-x86)  arch=64 ;;
        --no-64bit|--no-x86-64)         arch=32 ;;
        --release)       mode=both ;;
        --release-only)  mode=release ;;
        --cross=*)  prefix=${1#*=} ;;
        --image=*)  image=${1#*=} ;;
        --xd=*)     XD_DIR=${1#*=} ;;
        # --to sets the destination register; it just assigns $dest, regardless of
        # position, so a later --extract (or future action) reads it, and it may be
        # repeated to redirect subsequent extracts. --extract queues a copy of a
        # build-dir file to the destination current at that point.
        --to)        shift; dest=${1:-} ;;
        --to=*)      dest=${1#*=} ;;
        --extract)   shift; extracts="${extracts:+$extracts$NL}${dest}${TAB}${1:-}" ;;
        --extract=*) extracts="${extracts:+$extracts$NL}${dest}${TAB}${1#*=}" ;;
        --)         shift
                    for _a in "$@"; do
                        if [ -n "$extra_make" ]; then
                            extra_make="$extra_make $(shell_quote "$_a")"
                        elif [ "$_a" = -- ]; then
                            extra_make=--
                        else
                            extra="${extra:+$extra }$(shell_quote "$_a")"
                        fi
                    done
                    break ;;
        *)          echo "run-xd.sh: unknown argument: $1" >&2; exit 2 ;;
    esac
    shift
done

# Derive the cross prefix and the image arch-drop from $arch (--cross overrides
# the prefix). run-xd.sh targets one arch, and the flag it forwards to wine.sh
# drops the OTHER, so a freshly built image carries only what this run needs.
if [ "$arch" = 32 ]; then
    : "${prefix:=i686-w64-mingw32-}";   img_arch_flag="--32bit --no-64bit"
else
    : "${prefix:=x86_64-w64-mingw32-}"; img_arch_flag="--no-32bit"
fi

# The win32 spec forces CONFIG+=debug_and_release (both variants), so a single
# variant means stripping that (and build_all) via qmake args before XD build.sh's
# `--`, and letting XD build.sh's own --debug (its default) / --release pick which
# variant, so XD build.sh and qmake agree on debug-vs-release. "both" keeps the
# spec default. (XD build.sh = the framework builder run in-container, NOT the
# image build.sh in this dir, which has no such flag.)
# The single-variant CONFIG is a plain command-line one, with XD's
# `no_debug_and_release` flag, which stops qt_module.prf (and the helper-lib
# and plugin features) from adding debug_and_release back while the .pro is
# read. Under qmake's `-after` instead, a Qt module names itself while the dual
# config is still set (`Qt5CoreE.dll`, no `d`), but links its dependencies
# after it is gone (`libQt5CoredE.a`), so the two never match.
case "$mode" in
    debug)   bmodeflag=  ;          modecfg="CONFIG+=no_debug_and_release CONFIG-=debug_and_release CONFIG-=build_all CONFIG-=release CONFIG+=debug" ;;
    release) bmodeflag=--release ;  modecfg="CONFIG+=no_debug_and_release CONFIG-=debug_and_release CONFIG-=build_all CONFIG-=debug CONFIG+=release" ;;
    both)    bmodeflag=  ;          modecfg= ;;
esac

# IMPORTANT: Apply mode settings only to cross builds that set them.
# Keep the mode settings on the qmake side of the make argument separator.
if [ "$cross" -eq 1 ] && [ -n "$modecfg" ]; then
    extra="${extra:+$extra }$modecfg"
fi
if [ -n "$extra_make" ]; then
    extra="${extra:+$extra }$extra_make"
fi

[ -f "$XD_DIR/build.sh" ] || {
    echo "run-xd.sh: no build.sh under XD_DIR=$XD_DIR" >&2; exit 1; }

DOCKER=${DOCKER:-docker}
. "$SCRIPT_DIR/filc.sh"
prepare_filc() {
    filc_mount_arg=
    [ "$with_filc" = 1 ] || return 0
    if [ "$nodocker" = 1 ]; then
        filc_ensure_host
        return $?
    fi
    # shellcheck disable=SC2086  # img_arch_flag contains separate options.
    DOCKER="$DOCKER" "$SCRIPT_DIR/wine.sh" --mingw --name="$image" \
        --filc $img_arch_flag || return 1
    filc_mount_arg=$(filc_forward "$image") || return 1
}
# Cross toolchain override forwarded to the image's ${triple}-gcc/-g++ wrappers
# (docker: an -e flag; --no-docker: exported before the shared build runs).
tc_env=; [ -n "$mingw_tc" ] && tc_env="-e XD_MINGW_TOOLCHAIN=$mingw_tc"
BUILD_DIR=${XD_BUILD_DIR:-$("$XD_DIR/build.sh" --get=build-dir 2>/dev/null || true)}
[ -n "$BUILD_DIR" ] || BUILD_DIR=$(dirname "$XD_DIR")/build/$(basename "$XD_DIR")

# glob_to_ere: turn a shell glob into an anchored-ready ERE. `**/` crosses zero or
# more directories, a lone `**` matches anything, `*` and `?` stay within one path
# segment, `[...]` classes pass through; ERE metacharacters are escaped. Uses two
# control-char placeholders so the `**`->`.*` rewrite is not re-touched by `*`.
glob_to_ere() {
    _soh=$(printf '\001'); _stx=$(printf '\002')
    # Order matters: convert glob '?' BEFORE introducing the literal '?' in the
    # '(.*/)?' rewrite of '**/', or that '?' would be clobbered too.
    printf '%s' "$1" | sed \
        -e 's/[.^$+(){}|\\]/\\&/g' \
        -e 's/?/[^\/]/g' \
        -e "s#\\*\\*/#$_soh#g" \
        -e "s/\\*\\*/$_stx/g" \
        -e 's/\*/[^\/]*/g' \
        -e "s#$_soh#(.*/)?#g" \
        -e "s/$_stx/.*/g"
}

# --extract: copy build-dir file(s) matching each queued pattern to its --to
# destination (relative structure preserved), print each full path, then exit --
# no image, no build. A pattern starting with '^' is an ERE regexp; one containing
# * ? or [ is a glob (** crosses directories); anything else is a literal path.
# All match against paths relative to BUILD_DIR (its default prefix); an absolute
# path is copied verbatim to <dest>/<basename>.
if [ -n "$extracts" ]; then
    _rc=0
    printf '%s\n' "$extracts" | while IFS="$TAB" read -r d pat; do
        [ -n "$pat" ] || continue
        case "$pat" in
            /*)  # absolute literal -> <dest>/<basename>
                if [ -e "$pat" ]; then
                    mkdir_owned "$d" && cp -p "$pat" "$d/" \
                        && printf '%s\n' "$(cd "$d" && pwd)/$(basename "$pat")" || exit 3
                else
                    echo "run-xd.sh: --extract: no such file: $pat" >&2; exit 3
                fi
                continue ;;
            ^*)  _matches=$( ( cd "$BUILD_DIR" && find . -type f 2>/dev/null ) \
                    | sed 's#^\./##' | grep -E -- "$pat" ) ;;
            *[*?[]*)  _re=$(glob_to_ere "$pat")
                _matches=$( ( cd "$BUILD_DIR" && find . -type f 2>/dev/null ) \
                    | sed 's#^\./##' | grep -E -- "^${_re}\$" ) ;;
            *)  if [ -e "$BUILD_DIR/$pat" ]; then _matches=$pat; else _matches=; fi ;;
        esac
        if [ -z "$_matches" ]; then
            echo "run-xd.sh: --extract: no match for '$pat' under $BUILD_DIR" >&2; exit 3
        fi
        printf '%s\n' "$_matches" | while IFS= read -r rel; do
            [ -n "$rel" ] || continue
            mkdir_owned "$d/$(dirname "$rel")" || exit 3
            cp -p "$BUILD_DIR/$rel" "$d/$rel" || exit 3
            printf '%s\n' "$(cd "$d" && pwd)/$rel"
        done || exit 3
    done || _rc=$?
    exit "$_rc"
fi

# ---------------------------------------------------------------------------
# --test / --project: build a project (XD by default) and run its tests under
# wine, in the cross image. XD is always forwarded (qmake, mkspecs,
# build-handler, and its Windows Qt DLLs); with --project the named project's
# tree + build dir are forwarded too and IT is what gets built/tested, with XD
# assumed already built.
#
# Tests run via `make check`, whose recipe is `$(TESTRUNNER) <binary>`; we set
# TESTRUNNER=wine, WINEPATH (XD bin/lib + the project's DLL dirs), a writable
# WINEPREFIX (a --user uid cannot write /opt or /tmp), and a headless Xvfb.
# ---------------------------------------------------------------------------
if [ "$testmode" -eq 1 ] || [ "$project_set" -eq 1 ]; then
    if [ "$project_set" -eq 1 ]; then
        [ -n "$project" ] || { echo "run-xd.sh: --project needs a .pro path" >&2; exit 2; }
        case "$project" in /*) : ;; *) project=$(pwd)/$project ;; esac
        proj_dir=$(cd "$(dirname "$project")" 2>/dev/null && pwd) \
            || { echo "run-xd.sh: --project: no dir for $project" >&2; exit 1; }
        project=$proj_dir/$(basename "$project")
        [ -f "$project" ] || { echo "run-xd.sh: --project: no such .pro: $project" >&2; exit 1; }
        proj_build=$(dirname "$proj_dir")/build/$(basename "$proj_dir")
        # XD forbids in-tree builds (its mkspecs error() if OUT_PWD is under XD).
        # A project that LIVES inside XD (e.g. its vendored openssl) would shadow
        # in-tree, so redirect it OUTSIDE XD, mirroring XD's own external root.
        xd_internal=0
        case "$proj_dir/" in
            "$XD_DIR"/*) xd_internal=1
                proj_build=$(dirname "$XD_DIR")/build/xd-$(basename "$proj_dir") ;;
        esac
        mode_xd=0
    else
        project=$XD_DIR/XD-mini.pro; proj_dir=$XD_DIR; proj_build=$BUILD_DIR; mode_xd=1
        xd_internal=0
    fi
    mkdir_owned "$proj_build"

    # Image is only needed when running in docker (native or cross); --no-docker
    # runs on the host and needs none.
    if [ "$nodocker" -eq 0 ] && ! $DOCKER image inspect "$image" >/dev/null 2>&1; then
        echo "run-xd.sh: image '$image' missing -- building (--mingw $img_arch_flag)"
        # shellcheck disable=SC2086
        DOCKER="$DOCKER" "$SCRIPT_DIR/wine.sh" --mingw $img_arch_flag \
            || { echo "run-xd.sh: image build failed" >&2; exit 1; }
    fi

    prepare_filc || exit 1
    # Stale foreign .prl cleanup on XD's lib -- only when cross-linking XD's win32
    # libs (a native build wants the native .prl kept in place).
    if [ "$cross" -eq 1 ] && [ -d "$XD_DIR/lib" ]; then
        mkdir_owned "$XD_DIR/lib/.native-prl-backup"
        for p in "$XD_DIR"/lib/*.prl; do
            [ -e "$p" ] || continue
            if grep -qE 'QMAKE_PRL_CONFIG[^=]*=.*(linux|unix|macx|darwin|freebsd|android|solaris)' "$p" 2>/dev/null; then
                mv "$p" "$XD_DIR/lib/.native-prl-backup/" 2>/dev/null || true
            fi
        done
    fi

    wine_arch=win64; [ "$arch" = 32 ] && wine_arch=win32
    do_build=1; [ "$testonly" -eq 1 ] && do_build=0

    # build.sh / build-handler args. Cross adds --cross-compile (and, for the XD
    # framework path, --save-space, the win32 build-order optimisation); the
    # modecfg (strip debug_and_release) only matters under the win32 spec, which
    # forces it. A native (linux) build uses none of these.
    if [ "$cross" -eq 1 ]; then bhcross=--cross-compile; else bhcross=; fi
    xd_test_args="--headless --no-progress"
    [ "$cross" -eq 1 ] && xd_test_args="--cross-compile --save-space $xd_test_args"
    [ -n "$bmodeflag" ] && xd_test_args="$xd_test_args $bmodeflag"
    quoted_testsub=$(shell_quote "$testsub")
    xd_test_args="$xd_test_args --test${testsub:+ $quoted_testsub}"
    [ -n "$extra" ]   && xd_test_args="$xd_test_args $extra"
    # build args for the --project build (make check runs separately below).
    pbuild_args="$bhcross --headless --no-progress"
    [ -n "$bmodeflag" ] && pbuild_args="$pbuild_args $bmodeflag"
    [ -n "$extra" ]   && pbuild_args="$pbuild_args $extra"

    proj_parent=$(dirname "$proj_dir")
    triple=${prefix%-}   # cross prefix without the trailing '-' (the target triple)
    compat_dir="$SCRIPT_DIR/mingw-compat"   # bundled stubs for headers MinGW lacks
    cscript='
      set -e
      XD="'"$XD_DIR"'"; PRJ="'"$project"'"; PRJDIR="'"$proj_dir"'"; PBUILD="'"$proj_build"'"
      MODE_XD='"$mode_xd"'; DO_BUILD='"$do_build"'; DO_TEST='"$testmode"'
      TESTSUB='"$quoted_testsub"'; TESTALL='"$testall"'; CROSS='"$cross"'
      XDINT='"$xd_internal"'
      TRIPLE="'"$triple"'"; PRJPARENT="'"$proj_parent"'"; COMPAT="'"$compat_dir"'"
      QM="$XD/bin/qmake-linux"; SPEC="$XD/mkspecs/linux-g++"
      # Writable HOME (a --user uid cannot write /opt or /tmp): used BOTH for the
      # qmake property store AND wine, so `-set CROSS_COMPILE` and every later
      # qmake read the SAME store (else CROSS_COMPILE is lost -> plain g++).
      export HOME="$PBUILD/.winehome"; mkdir -p "$HOME"
      [ "$CROSS" = 1 ] && "$QM" -set CROSS_COMPILE "'"$prefix"'" >/dev/null 2>&1

      if [ "$DO_TEST" = 1 ] && [ "$CROSS" = 1 ]; then
          export WINEPREFIX="$HOME/prefix"
          export WINEARCH="'"$wine_arch"'" WINEDEBUG=-all WINEDLLOVERRIDES="mscoree,mshtml="
          mkdir -p "$WINEPREFIX"
          Xvfb :99 -screen 0 1024x768x24 >/dev/null 2>&1 & sleep 2
          export DISPLAY=:99
          wineboot -i >/dev/null 2>&1 || true
          WINEPATH="$(winepath -w "$XD/bin" 2>/dev/null);$(winepath -w "$XD/lib" 2>/dev/null)"
          # MinGW runtime DLLs (libstdc++-6/libgcc/libwinpthread) the cross exe
          # needs at run time -- posix threading (the default toolchain alternative).
          for _n in libstdc++-6.dll libwinpthread-1.dll; do
              _f=$(find /usr/lib/gcc/*-w64-mingw32 /usr/*-w64-mingw32/lib -name "$_n" 2>/dev/null \
                     | grep -E "posix|/lib/" | head -1)
              [ -n "$_f" ] && WINEPATH="$WINEPATH;$(winepath -w "$(dirname "$_f")" 2>/dev/null)"
          done
          export WINEPATH TESTRUNNER="wine"
      elif [ "$DO_TEST" = 1 ]; then
          # Native (linux) tests: the binaries run directly (no TESTRUNNER); just
          # give Qt a headless platform so GUI-touching tests do not need an X server.
          export QT_QPA_PLATFORM=offscreen
      fi

      if [ "$MODE_XD" = 1 ]; then
          # Framework build + tests/auto build + `make check`, all via build.sh.
          cd "$XD"; exec ./build.sh '"$xd_test_args"'
      fi

      # --project: build the whole project via XD build-handler, then `make check`
      # in the resolved dir(s). Source build-handler so we drive the SAME template
      # (and its --get=build-dir) XD would, so the build dir is template-accurate
      # (subdirs = no -mode suffix; app/makefile = -<mode>) rather than guessed.
      export XD_DIR="$XD" BH_ROOT="$PRJDIR" BH_SCRIPT_NAME=run-xd
      cd "$PRJDIR"
      . "$XD/tools/build-handler.sh"
      mkdir -p "$PBUILD"
      # A project inside XD must build OUTSIDE XD (its in-tree guard). PBUILD is
      # already that external dir; force build-handler to honour it (it otherwise
      # derives dirname(BH_ROOT)/build/... which, for an XD-internal project, is
      # in-tree) so its qmake, --get, and sub-builds all land there.
      [ "$XDINT" = 1 ] && export BUILD_DIR="$PBUILD"
      # Detect the template from an OUT-OF-SOURCE dir: a project may refuse an
      # in-source qmake (some .qmake.conf error() on OUT==PWD), which would blank
      # the template and misroute us to the app driver (wrong -mode build dir).
      tmpl=$( cd "$PBUILD" && "$QM" -E -spec "$SPEC" "$PRJ" 2>/dev/null | sed -n "s/^TEMPLATE = //p" | head -1 )
      [ "$tmpl" = subdirs ] && bht=bh_template_subdirs || bht=bh_template_app
      # Exact out-of-source build dir (subshell: --get prints it then exit 0).
      BD=$( $bht "$PRJ" --get=build-dir '"$pbuild_args"' 2>/dev/null | tail -1 )
      [ -n "$BD" ] || { echo "run-xd.sh: cannot resolve build dir for $PRJ" >&2; exit 1; }

      if [ "$CROSS" = 1 ]; then
          # Windows-header case shim: MSVC-oriented code includes headers by mixed
          # case (<WinSock2.h>), but MinGW ships them lower-case, so on a
          # case-sensitive filesystem they are not found. For each mixed-case,
          # slash-less <...> header the sources reference, symlink it to the real
          # MinGW header (matched case-insensitively) in a shim dir on CPATH. This
          # is a no-op for projects that already use the correct case.
          SHIM="$PBUILD/.winhdr-shim"; rm -rf "$SHIM"; mkdir -p "$SHIM"
          MINGWINC="/usr/$TRIPLE/include"
          for name in $(grep -rhoE "#[[:space:]]*include[[:space:]]*<[A-Za-z0-9_]+\.[hH]>" "$PRJPARENT" 2>/dev/null | grep -oE "[A-Za-z0-9_]+\.[hH]" | sort -u); do
              case "$name" in *[A-Z]*) : ;; *) continue ;; esac   # only mixed-case names
              [ -e "$SHIM/$name" ] && continue
              match=$(ls -1 "$MINGWINC" 2>/dev/null | grep -ixF "$name" | head -1)
              [ -n "$match" ] && ln -s "$MINGWINC/$match" "$SHIM/$name"
          done
          nshim=$(ls -1 "$SHIM" 2>/dev/null | wc -l)
          echo "run-xd.sh: winhdr-shim: $nshim mixed-case Windows header alias(es)"
          # Shim first (aliases to real headers), then bundled stubs for headers
          # MinGW lacks entirely (searched last, so they only fill genuine gaps).
          export CPATH="$SHIM${CPATH:+:$CPATH}"
          [ -d "$COMPAT" ] && export CPATH="$CPATH:$COMPAT"

          # Some build steps run a freshly-built Windows exe on the host to make
          # an artifact -- e.g. SoftEther file-bundle runs the service exe to pack
          # hamcore.se2. Provide a wine runtime + an `xdwine` shim on PATH so those
          # steps work under cross-compile. xdwine runs a produced exe under wine,
          # translating existing-path args to wine (Z:\) paths so the program gets
          # valid Windows paths; WINEPATH carries the Qt/MinGW runtime DLLs.
          export WINEPREFIX="$HOME/prefix" WINEARCH="'"$wine_arch"'"
          export WINEDEBUG=-all WINEDLLOVERRIDES="mscoree,mshtml="
          mkdir -p "$WINEPREFIX"; wineboot -i >/dev/null 2>&1 || true
          _wp="$(winepath -w "$XD/bin" 2>/dev/null);$(winepath -w "$XD/lib" 2>/dev/null)"
          for _n in libstdc++-6.dll libgcc_s_seh-1.dll libwinpthread-1.dll; do
              _f=$(find /usr/lib/gcc/*-w64-mingw32 /usr/*-w64-mingw32/lib -name "$_n" 2>/dev/null | grep -E "posix|/lib/" | head -1)
              [ -n "$_f" ] && _wp="$_wp;$(winepath -w "$(dirname "$_f")" 2>/dev/null)"
          done
          export WINEPATH="$_wp"
          _wbin="$HOME/wbin"; mkdir -p "$_wbin"
          {
            echo "#!/bin/sh"
            echo "prog=\$1; shift; a2="
            echo "for a in \"\$@\"; do case \"\$a\" in /*) [ -e \"\$a\" ] && a=\$(winepath -w \"\$a\" 2>/dev/null) ;; esac; a2=\"\$a2 \$a\"; done"
            echo "exec wine \"\$prog\" \$a2"
          } > "$_wbin/xdwine"
          chmod +x "$_wbin/xdwine"; export PATH="$_wbin:$PATH"
      fi

      if [ "$DO_BUILD" = 1 ]; then ( $bht "$PRJ" '"$pbuild_args"' ); fi
      [ "$DO_TEST" = 1 ] || exit 0

      if [ "$CROSS" = 1 ]; then
          # The just-built project DLLs must be on WINEPATH for its test exes to load.
          for d in $(find "$BD" -name "*.dll" 2>/dev/null | xargs -r -n1 dirname | sort -u); do
              WINEPATH="$WINEPATH;$(winepath -w "$d" 2>/dev/null)"
          done
          export WINEPATH
      fi

      # Resolve which build dir(s) to `make check` in (all relative to BD).
      checkdirs=""
      if [ -n "$TESTSUB" ]; then
          case "$TESTSUB" in *.pro) checkdirs="$BD/$(dirname "$TESTSUB")" ;; *) checkdirs="$BD/$TESTSUB" ;; esac
      elif [ "$TESTALL" = 1 ]; then
          # Every .pro whose QT contains testlib (parsed via qmake -E, not guessed).
          # (Future: also accept CONFIG containing testcase.)
          for p in $(find "$PRJDIR" -name "*.pro" ! -path "*/build/*" 2>/dev/null); do
              qt=$( cd "$PBUILD" && "$QM" -E -spec "$SPEC" "$p" 2>/dev/null | sed -n "s/^QT = //p" | head -1 )
              case " $qt " in *" testlib "*) rel=${p#"$PRJDIR"/}; checkdirs="$checkdirs $BD/$(dirname "$rel")" ;; esac
          done
      elif [ "$tmpl" = subdirs ]; then
          checkdirs="$BD"
      else
          for c in tests/tests.pro test/test.pro; do
              [ -f "$PRJDIR/$c" ] && { checkdirs="$BD/$(dirname "$c")"; break; }
          done
      fi
      [ -n "$checkdirs" ] || { echo "run-xd.sh: no tests found for $PRJ" >&2; exit 1; }

      # debug-xd.sh passes its debugger via a file in the (mounted) build dir --
      # not an env var: `sudo docker` strips the environment, and the command is
      # multi-line so it cannot ride the command line safely. (if/then, not &&:
      # a false test under this script'"'"'s set -e would abort a normal run.)
      # Consume-once: read then immediately delete, so a killed debug run (which
      # hangs later, in winedbg) cannot leave the hook behind to hijack the next
      # plain `--test` into the debugger. Deletion here precedes that hang.
      if [ -f "$PBUILD/.xd-debug-cmd" ]; then XD_DEBUG_CMD=$(cat "$PBUILD/.xd-debug-cmd"); rm -f "$PBUILD/.xd-debug-cmd"; fi
      if [ -n "${XD_DEBUG_CMD:-}" ]; then
          # debug-xd.sh hook: instead of `make check`, run a debugger over the
          # target in the fully-prepared wine env (WINEPREFIX/WINEPATH/Xvfb all
          # set above). Resolve the target exe from the first check dir'"'"'s Makefile
          # (TARGET in DESTDIR), export it as DEBUG_EXE, and cd there so DLLs and
          # the wrapper resolve exactly as `make check` would.
          # A `--debug=<rel.pro>` picks a SPECIFIC project to run (e.g. the app,
          # not the test runner); debug-xd.sh writes its project-relative dir here.
          # Otherwise resolve the test exe from the check dir: the leaf TARGET may
          # be $d itself (an app .pro) or, for a subdirs project, a child whose
          # `check:` recipe runs the exe via target_wrapper.
          _dbgpro=; [ -f "$PBUILD/.xd-debug-pro" ] && { _dbgpro=$(cat "$PBUILD/.xd-debug-pro"); rm -f "$PBUILD/.xd-debug-pro"; }
          if [ -n "$_dbgpro" ]; then
              # qmake names a subdir app'"'"'s makefile Makefile.<target>, not Makefile;
              # pick the one in the .pro build dir that actually declares a TARGET.
              d="$BD/$(dirname "$_dbgpro")"
              mk=$(grep -l "^TARGET " "$d"/Makefile "$d"/Makefile.* 2>/dev/null | head -1)
              [ -n "$mk" ] || mk="$d/Makefile"
          else
              d=$(set -- $checkdirs; echo "$1"); [ -d "$d" ] || d="$BD"
              mk="$d/Makefile"
              if ! grep -q "^TARGET " "$mk" 2>/dev/null; then
                  mk=$(grep -rl "target_wrapper" "$d" --include=Makefile 2>/dev/null | head -1)
              fi
              [ -n "$mk" ] && [ -f "$mk" ] || mk="$d/Makefile"
          fi
          cd "$(dirname "$mk")"
          # DESTDIR_TARGET is the authoritative exe path (relative to the makefile);
          # fall back to DESTDIR + TARGET.
          DEBUG_EXE=$(sed -n "s/^DESTDIR_TARGET *= *//p" "$mk" 2>/dev/null | head -1)
          if [ -z "$DEBUG_EXE" ]; then
              _t=$(sed -n "s/^TARGET *= *//p" "$mk" 2>/dev/null | head -1)
              _dd=$(sed -n "s/^DESTDIR *= *//p" "$mk" 2>/dev/null | head -1)
              case "$_t" in *.exe) : ;; *) _t="$_t.exe" ;; esac
              DEBUG_EXE="$_dd/$_t"
          fi
          [ -f "$DEBUG_EXE" ] || DEBUG_EXE=$(find "$d" "$BD" -name "$(basename "$DEBUG_EXE")" 2>/dev/null | head -1)
          export DEBUG_EXE BD
          echo ">> debug target: $DEBUG_EXE"
          exec sh -c "$XD_DEBUG_CMD"
      fi

      rc=0
      for d in $checkdirs; do
          [ -d "$d" ] || { echo "run-xd.sh: test build dir missing: $d (build it first)" >&2; rc=1; continue; }
          echo ">> make check in ${d#"$BD"/}"
          ( cd "$d" && make -k check ) || rc=1
      done
      exit $rc
    '
    # Run the SAME shared $cscript either inside the image or, with --no-docker,
    # directly on the host -- identical logic, different executor (the host reaches
    # every path natively, so it needs no bind mounts).
    # debug-xd.sh sets XD_DEBUG_CMD; stage it as a file in the (mounted) build dir
    # so the container reads it (env vars do not survive `sudo docker`). Cleaned
    # up after the run.
    _dbgfile=; _dbgprofile=; if [ -n "${XD_DEBUG_CMD:-}" ]; then
        _dbgfile="$proj_build/.xd-debug-cmd"; mkdir_owned "$proj_build"
        printf '%s' "$XD_DEBUG_CMD" > "$_dbgfile"
        # Optional: a specific project to debug (its project-relative .pro), so the
        # hook runs THAT exe (e.g. the app) rather than the test runner.
        if [ -n "${XD_DEBUG_PRO:-}" ]; then
            _dbgprofile="$proj_build/.xd-debug-pro"
            printf '%s' "$XD_DEBUG_PRO" > "$_dbgprofile"
        fi
    fi
    _rc=0
    if [ "$nodocker" -eq 1 ]; then
        [ -n "$mingw_tc" ] && export XD_MINGW_TOOLCHAIN="$mingw_tc"
        as_owner sh -c "$cscript" || _rc=$?
    else
        # Mount the project PARENT (covers both its source tree and its
        # out-of-source build/ sibling, whatever -mode suffix the template picks);
        # XD + XD build dir are always mounted. Overlaps are harmless (same paths).
        mounts="-v $XD_DIR:$XD_DIR -v $BUILD_DIR:$BUILD_DIR"
        [ -z "$filc_mount_arg" ] || mounts="$mounts -v $filc_mount_arg"
        # A Fil-C-built qmake (bin/qmake-linux from --memory-safe) is a native ELF
        # whose interpreter lives under ~/.fil-c at an absolute path baked into the
        # binary; mount it so the binary can exec in the image. Unused (harmless)
        # when qmake is an ordinary build and the directory is absent.
        [ -d "$HOME/.fil-c" ] && mounts="$mounts -v $HOME/.fil-c:$HOME/.fil-c"
        [ "$mode_xd" = 0 ] && mounts="$mounts -v $proj_parent:$proj_parent"
        if [ "$mode_xd" = 0 ]; then
            # Nested repositories can place their build tree outside the project
            # parent. Use build-handler's own root calculation for that mount.
            project_build_root=$(BH_ROOT="$proj_dir"; . "$XD_DIR/tools/build-handler.sh"; bh_build_dir_root "$proj_dir")
            mkdir_owned "$project_build_root"
            mounts="$mounts -v $project_build_root:$project_build_root"
        fi
        # An XD-internal project's build dir sits outside both mounts above.
        [ "$xd_internal" = 1 ] && mounts="$mounts -v $(dirname "$proj_build"):$(dirname "$proj_build")"
        [ -d "$compat_dir" ] && mounts="$mounts -v $compat_dir:$compat_dir:ro"
        # Under a debugger, keep container stdin open (-i) so winedbg reads the
        # console; the command itself arrives via the staged file above.
        dbg_env=; [ -n "$_dbgfile" ] && dbg_env="-i"
        # shellcheck disable=SC2086  # $mounts / $tc_env / $dbg_env are intentionally word-split.
        $DOCKER run --rm --user "$owner_uid:$owner_gid" -e HOME=/tmp $tc_env $dbg_env \
            $mounts -w "$XD_DIR" "$image" sh -c "$cscript" || _rc=$?
    fi
    [ -n "$_dbgfile" ] && rm -f "$_dbgfile"
    [ -n "$_dbgprofile" ] && rm -f "$_dbgprofile"
    exit $_rc
fi

# build_complete: succeed (0) iff the .qmake.save_space marker exists and every
# target it records is present (they survive --save-space's object wipe). Leaves
# $_have/$_tot/$_miss set for the caller (runs in this shell, so they persist).
build_complete() {
    _m=$BUILD_DIR/.qmake.save_space
    _have=0 _tot=0 _miss=
    [ -s "$_m" ] || return 1
    set -f
    for _t in $(awk -F"$TAB" 'NF>=3{print $3}' "$_m" | sort -u); do
        _tot=$((_tot + 1))
        if [ -f "$_t" ]; then _have=$((_have + 1)); else _miss="${_miss:+$_miss$NL}  $_t"; fi
    done
    set +f
    [ "$_tot" -gt 0 ] && [ -z "$_miss" ]
}

# --no-build: report build status and exit -- never build.
if [ "$nobuild" -eq 1 ]; then
    if [ ! -s "$BUILD_DIR/.qmake.save_space" ]; then
        echo "XD build: not built yet (no marker at $BUILD_DIR/.qmake.save_space)."
    elif build_complete; then
        echo "XD build: complete -- all $_tot recorded target(s) present under $XD_DIR."
    else
        echo "XD build: incomplete -- $_have/$_tot target(s) present; missing:"
        printf '%s\n' "$_miss"
    fi
    exit 0
fi

# Default: build only if not already complete. --build and --watch force a build
# regardless; XD's build.sh then decides what actually needs recompiling.
if [ "$forcebuild" -eq 0 ] && [ "$watch" -eq 0 ] && build_complete; then
    echo "XD build: already complete -- all $_tot target(s) present under $XD_DIR."
    echo "  (pass --build to build anyway, or --no-build to just check.)"
    exit 0
fi

# --build path: ensure the cross image, clear stale foreign .prl, then build.
# Build the cross image on demand (wine.sh no-ops if it already exists, whatever
# arch(es) it was built with; this only fires on a truly missing image).
if [ "$nodocker" -eq 0 ] && ! $DOCKER image inspect "$image" >/dev/null 2>&1; then
    echo "run-xd.sh: image '$image' missing -- building (--mingw $img_arch_flag)"
    # shellcheck disable=SC2086  # img_arch_flag is intentionally word-split.
    DOCKER="$DOCKER" "$SCRIPT_DIR/wine.sh" --mingw $img_arch_flag \
        || { echo "run-xd.sh: image build failed" >&2; exit 1; }
fi

prepare_filc || exit 1

# 1. Move aside any stale, foreign-platform .prl. A .prl records a lib's
#    transitive link inputs; a win32 build reads them via link_prl. A leftover
#    native one makes the win32 link pull a Unix target/flag -- the native .so
#    ("file in wrong format") or -lGL (no such lib on MinGW). Match on the
#    platform tokens in QMAKE_PRL_CONFIG, which a win32/mingw .prl never carries,
#    so both shared (.so) and static (.a) native .prl are caught. POSIX-portable
#    (no \b): these tokens only appear in the CONFIG line.
libdir=$XD_DIR/lib
if [ "$cross" -eq 1 ] && [ -d "$libdir" ]; then
    mkdir_owned "$libdir/.native-prl-backup"
    for p in "$libdir"/*.prl; do
        [ -e "$p" ] || continue
        if grep -qE 'QMAKE_PRL_CONFIG[^=]*=.*(linux|unix|macx|darwin|freebsd|android|solaris)' "$p" 2>/dev/null; then
            mv "$p" "$libdir/.native-prl-backup/" 2>/dev/null || true
        fi
    done
fi

# 2 + 3. Build in the image, forwarding only XD and its build dir. Extra build.sh
# args (after run-xd.sh's `--`) go before the mode CONFIG for qmake.
buildargs="--headless --no-progress"
[ "$cross" -eq 1 ]  && buildargs="--cross-compile --save-space $buildargs"
[ -n "$bmodeflag" ] && buildargs="$buildargs $bmodeflag"
[ -n "$extra" ]     && buildargs="$buildargs $extra"
mkdir_owned "$BUILD_DIR"
# Cross needs the CROSS_COMPILE qmake property (the only channel that reaches
# sub-projects under qmake -r); native builds with the host toolchain, no prop.
if [ "$cross" -eq 1 ]; then
    _cmd="./bin/qmake-linux -set CROSS_COMPILE $prefix && exec ./build.sh $buildargs"
else
    _cmd="exec ./build.sh $buildargs"
fi
# Same command, run inside the image or -- with --no-docker -- on the host.
run_build() {
    # BUILD_DIR goes to build.sh too, which else falls back to its own
    # default build dir, whatever XD_BUILD_DIR named.
    if [ "$nodocker" -eq 1 ]; then
        [ -n "$mingw_tc" ] && export XD_MINGW_TOOLCHAIN="$mingw_tc"
        ( cd "$XD_DIR" && BUILD_DIR="$BUILD_DIR" as_owner sh -c "$_cmd" )
    else
        # Mount ~/.fil-c so a Fil-C-built qmake can exec (see the mounts= block above).
        filc_mount=""
        [ -d "$HOME/.fil-c" ] && filc_mount="-v $HOME/.fil-c:$HOME/.fil-c"
        [ -z "$filc_mount_arg" ] || filc_mount="$filc_mount -v $filc_mount_arg"
        # shellcheck disable=SC2086  # $tc_env and $filc_mount are intentionally word-split.
        $DOCKER run --rm \
            --user "$owner_uid:$owner_gid" \
            -e HOME=/tmp -e BUILD_DIR="$BUILD_DIR" $tc_env \
            -v "$XD_DIR:$XD_DIR" \
            -v "$BUILD_DIR:$BUILD_DIR" \
            $filc_mount \
            -w "$XD_DIR" \
            "$image" \
            sh -c "$_cmd"
    fi
}

if [ "$watch" -eq 0 ]; then
    run_build
    exit $?
fi

# 4. --watch: run to completion, then read the verdict from the make log.
run_build >/dev/null 2>&1 || true
ml=$(ls -t "$BUILD_DIR"/logs/*make*.log 2>/dev/null | head -1 || true)
if [ -z "${ml:-}" ]; then
    echo "run-xd.sh: no make log under $BUILD_DIR/logs" >&2; exit 1
fi
if grep -qE ': error:|: fatal error:|undefined reference|cannot find|Error 127|\*\*\* \[' "$ml"; then
    mod=$(grep -oE 'sub-[a-z0-9_-]+' "$ml" | tail -1 || true)
    echo "XD cross-build FAILED at: ${mod:-?}"
    grep -E ': error:|: fatal error:|undefined reference|cannot find|Error 12?7|\*\*\* \[' "$ml" | tail -8
    exit 1
fi
dlls=$(find "$BUILD_DIR" -name '*.dll' 2>/dev/null | wc -l | tr -d ' ')
echo "XD cross-build settled cleanly: $dlls DLL(s) built."
exit 0
