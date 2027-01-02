#!/bin/sh
# Cross-compiler dispatch wrapper installed in the wine-mingw image as each
# ${triple}-gcc and ${triple}-g++ (the names XD's win32-g++ mkspec invokes). It
# keeps those names but chooses the actual compiler at RUN time:
#
#   * clang (the DEFAULT) -- it accepts the MSVC __try/__except SEH that gcc-mingw
#     rejects. clang cross-compiles to the mingw target using the gcc-mingw
#     sysroot/libstdc++ already in the image.
#   * the real gcc-mingw -- when $XD_MINGW_TOOLCHAIN is gcc (run-xd.sh --gcc).
#
# The baked default (@DEFAULT@) is set at image-build time from DEFAULT_MINGW.
# Target triple and C-vs-C++ are derived from the invoked name ($0), so one
# script serves every ${triple}-gcc/-g++.
self=${0##*/}
case "$self" in
    *-g++) triple=${self%-g++}; lang=cxx ;;
    *-gcc) triple=${self%-gcc}; lang=cc  ;;
    *) echo "mingw-clang-wrapper: unexpected name '$self'" >&2; exit 2 ;;
esac

case "${XD_MINGW_TOOLCHAIN:-@DEFAULT@}" in
    gcc|GCC)
        [ "$lang" = cxx ] && exec "/usr/bin/$triple-g++-posix" "$@"
        exec "/usr/bin/$triple-gcc-posix" "$@" ;;
esac

# clang path. Drop the handful of gcc-only flags clang errors on, preserving the
# exact quoting of every other argument by rotating the positional parameters.
n=$#
while [ "$n" -gt 0 ]; do
    a=$1; shift; n=$((n - 1))
    case "$a" in
        -fno-keep-inline-dllexport|-ffat-lto-objects|-fno-fat-lto-objects|-fuse-linker-plugin)
            continue ;;
    esac
    set -- "$@" "$a"
done

# -fms-extensions enables __try/__except; -Wno-unused-command-line-argument mutes
# the noise from gcc-only link flags (e.g. -mthreads) reaching a compile step.
if [ "$lang" = cxx ]; then
    # clang does not auto-find Debian's *-posix libstdc++ layout; point at it.
    g=$(ls -d /usr/lib/gcc/"$triple"/*-posix 2>/dev/null | sort | tail -1)
    # gcc/MSVC compatibility for C++ that predates strict clang:
    #  -fdelayed-template-parsing : parse template bodies at instantiation (MSVC
    #    style), so a helper like qHash() declared after the template still binds
    #    (clang's two-phase lookup otherwise rejects it).
    #  -Wno-invalid-constexpr : gcc tolerates a constexpr ctor that can't be
    #    constant-evaluated (e.g. one constructing a QMutex); clang errors.
    exec clang++ --target="$triple" -fms-extensions -fdelayed-template-parsing \
        -Wno-unused-command-line-argument -Wno-invalid-constexpr \
        -isystem "$g/include/c++" -isystem "$g/include/c++/$triple" \
        -isystem "$g/include/c++/backward" -B "$g" -L "$g" "$@"
fi
g=$(ls -d /usr/lib/gcc/"$triple"/*-posix 2>/dev/null | sort | tail -1)
exec clang --target="$triple" -fms-extensions -Wno-unused-command-line-argument \
    -B "$g" -L "$g" "$@"
