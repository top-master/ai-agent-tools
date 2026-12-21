# A debian:12-slim image with Wine, to RUN Windows binaries on Linux. Wine is a
# Win32/Win64 compatibility layer (it runs Windows PE binaries natively on the
# host CPU), NOT an emulator -- so no Windows VM is needed.
#
# MinGW is OPTIONAL: build with WITH_MINGW=1 (wine.sh --mingw) to also install
# the MinGW cross-compiler and cross-COMPILE Windows binaries in-image. Without
# it the image is run-only (smaller). `xvfb` (with the `xauth` its xvfb-run needs)
# is always present so GUI-touching QtTest binaries can run headlessly.
#
# Arch is 64-bit by default (ARCH_X86_64=1, ARCH_I686=0) and selects BOTH the
# wine runtime and the MinGW cross-compiler, so the image RUNS exactly the arch
# it BUILDS: 64-bit -> wine64 + g++-mingw-w64-x86-64; 32-bit -> wine32:i386 +
# g++-mingw-w64-i686. A 64-bit (win64) wineprefix also runs 32-bit .exe via
# WoW64, so a 64-bit image is a superset for running. Each MinGW arch is
# ~0.4-0.5 GB.
FROM debian:12-slim

ARG WITH_MINGW=0
ARG ARCH_X86_64=1
ARG ARCH_I686=0
# nasm assembler, installed by default (wine.sh passes WITH_NASM=1 unless
# --no-asm / --no-nasm); perlasm can emit NASM syntax, so keep it available.
ARG WITH_NASM=1
# Cross toolchain the MinGW image DEFAULTS to. `clang` (the default) accepts the
# MSVC __try/__except SEH syntax that gcc-mingw rejects; `gcc` keeps the plain
# gcc-mingw behaviour (wine.sh --gcc). A clang image still installs gcc-mingw for
# its sysroot/libstdc++ and can switch to gcc per-run via $XD_MINGW_TOOLCHAIN.
ARG DEFAULT_MINGW=clang
ARG WITH_PHP=0
ARG EXTRA_PACKAGES=""
ARG WITH_FILC=0
ARG FILC_VERSION=0.686
ARG FILC_RELEASE_URL=https://github.com/top-master/fil-c-llvm/releases/latest/download

# Wine lives in Debian's `contrib` component; the 32-bit runtime also needs the
# i386 architecture, added only when 32-bit is selected. debian:12-slim ships
# deb822 sources, so add `contrib` to every stanza's Components.
RUN set -e; \
    if [ "$ARCH_I686" = "1" ]; then dpkg --add-architecture i386; fi; \
    sed -i 's/^Components: .*/Components: main contrib/' \
        /etc/apt/sources.list.d/debian.sources; \
    apt-get update; \
    apt-get install -y --no-install-recommends wine ca-certificates xvfb xauth; \
    if [ "$WITH_NASM" = "1" ]; then \
        apt-get install -y --no-install-recommends nasm; \
    fi; \
    if [ "$ARCH_X86_64" = "1" ]; then \
        apt-get install -y --no-install-recommends wine64; \
    fi; \
    if [ "$ARCH_I686" = "1" ]; then \
        apt-get install -y --no-install-recommends wine32:i386; \
    fi; \
    if [ "$WITH_MINGW" = "1" ]; then \
        apt-get install -y --no-install-recommends g++ mingw-w64-tools make cmake git; \
        if [ "$ARCH_X86_64" = "1" ]; then \
            apt-get install -y --no-install-recommends g++-mingw-w64-x86-64; \
        fi; \
        if [ "$ARCH_I686" = "1" ]; then \
            apt-get install -y --no-install-recommends g++-mingw-w64-i686; \
        fi; \
    fi; \
    rm -rf /var/lib/apt/lists/*

# clang-based mingw (the default) -- see mingw-clang-wrapper.sh. clang cross-
# compiles with the gcc-mingw sysroot/libstdc++ (installed above) and accepts MSVC
# SEH (__try/__except). Install clang, bake the default toolchain into the shared
# wrapper, and expose it under every installed ${triple}-gcc/-g++ name (the names
# XD's mkspec calls). gcc's ar/windres/dlltool stay as-is (they take clang's COFF).
COPY mingw-clang-wrapper.sh /usr/local/lib/mingw-clang-wrapper.sh
RUN if [ "$WITH_MINGW" = "1" ] && [ "$DEFAULT_MINGW" = "clang" ]; then \
      apt-get update; \
      apt-get install -y --no-install-recommends clang lld; \
      rm -rf /var/lib/apt/lists/*; \
      sed -i "s/@DEFAULT@/$DEFAULT_MINGW/" /usr/local/lib/mingw-clang-wrapper.sh; \
      chmod +x /usr/local/lib/mingw-clang-wrapper.sh; \
      for t in x86_64-w64-mingw32 i686-w64-mingw32; do \
        [ -e "/usr/bin/$t-gcc-posix" ] || continue; \
        ln -sf /usr/local/lib/mingw-clang-wrapper.sh "/usr/local/bin/$t-gcc"; \
        ln -sf /usr/local/lib/mingw-clang-wrapper.sh "/usr/local/bin/$t-g++"; \
      done; \
    fi

RUN set -e; if [ "$WITH_PHP" = "1" ] || [ -n "$EXTRA_PACKAGES" ]; then \
      apt-get update; \
      if [ "$WITH_PHP" = "1" ]; then \
        apt-get install -y --no-install-recommends php-cli php-curl php-mysql php-mbstring php-xml php-zip; \
      fi; \
      if [ -n "$EXTRA_PACKAGES" ]; then \
        apt-get install -y --no-install-recommends $EXTRA_PACKAGES; \
      fi; \
      rm -rf /var/lib/apt/lists/*; \
    fi

# Fil-C-Light publishes an installer package for each Linux architecture.
RUN set -e; if [ "$WITH_FILC" = "1" ]; then \
      apt-get update; \
      apt-get install -y --no-install-recommends curl xz-utils; \
      arch="$(uname -m)"; \
      mkdir -p /tmp/filc-package; \
      curl -fL --retry 2 "$FILC_RELEASE_URL/optfil-$FILC_VERSION-linux-$arch.xz" -o /tmp/filc-package/installer.xz; \
      tar -xJf /tmp/filc-package/installer.xz -C /tmp/filc-package; \
      archive="$(find /tmp/filc-package -name fil.tar.xz -print -quit)"; \
      test -n "$archive"; \
      mkdir -p /opt; tar -xJf "$archive" -C /opt; \
      /opt/fil/bin/filcc --version >/dev/null; \
      rm -rf /tmp/filc-package /var/lib/apt/lists/*; \
    fi

# Wine writes its prefix under $HOME; give it a stable one, and disable the
# Gecko/Mono install prompts (they would hang a non-interactive run). NOTE: a
# --user run (uid without a passwd home) cannot write here, so run.sh/run-xd.sh
# point WINEPREFIX at a writable, forwarded dir of their own -- this prefix is
# only for root / the CMD.
ENV WINEPREFIX=/opt/wineprefix \
    WINEDEBUG=-all \
    WINEDLLOVERRIDES=mscoree,mshtml=

# Pre-create the prefix at build time (Xvfb gives wineboot a display), so the
# first `wine` at run time is fast. Prefix arch = win64 when 64-bit wine is
# present (WoW64 then also runs 32-bit), else win32.
RUN WINEARCH=$( [ "$ARCH_X86_64" = "1" ] && echo win64 || echo win32 ); \
    export WINEARCH; \
    xvfb-run -a sh -c 'wineboot --init && wineserver -w' 2>/dev/null || true

CMD ["wine", "--version"]
