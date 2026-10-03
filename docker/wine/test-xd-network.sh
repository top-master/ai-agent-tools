#!/bin/sh
# test-xd-network.sh -- verify XD's network- and openssl-related modules still
# build for LINUX (native), a thin wrapper around run-xd.sh. It is the guard used
# after changing the shared openssl submodule for win32: build the same openssl
# sources with the host toolchain to prove the change did not break Linux.
#
# It forwards --no-cross-compile to run-xd.sh (build for the host toolchain, no
# wine, no --save-space); passing --cross-compile to THIS script forwards
# --cross-compile (build win32) instead. Every other argument passes straight
# through to run-xd.sh -- in particular --no-docker, so a plain run builds in the
# image and `test-xd-network.sh --no-docker` builds directly on the host.
#
# A native build can overwrite XD's win32 artifacts (whatever its git ignore-list
# names -- bin, lib, plugins, mkspecs, ... -- except todo), so before a native
# build this backs them up with hardlinks (near-zero space; the build replaces
# files rather than editing them in place, so the backup keeps the originals).
# Run with --restore when the openssl work is done to put the win32 state back.
#
#   test-xd-network.sh [--cross-compile] [--restore] [extra run-xd.sh args]
#
# Env: XD_DIR (default $HOME/projects/xd), XD_NET_BACKUP (backup dir),
#      DOCKER (forwarded to run-xd.sh). See also wine.md.
set -eu

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
XD_DIR=${XD_DIR:-$HOME/projects/xd}
BAK=${XD_NET_BACKUP:-$XD_DIR/../.xd-net-backup}
# The openssl module (libeay32 + ssleay32); building it compiles every crypto/ssl
# source, so it fully exercises the openssl .pri changes. The network module
# (QtNetwork) only links these, so openssl is the meaningful build to verify.
target=${XD_NET_TARGET:-$XD_DIR/src/3rdparty/openssl-1.1.1w/openssl.pro}

# git ignore-list, top-level, minus todo -- the built artifacts to preserve.
ignored_entries() {
    ( cd "$XD_DIR" && git status --ignored --porcelain 2>/dev/null ) \
        | awk '$1=="!!"{print $2}' | awk -F/ '{print $1}' | sort -u \
        | grep -v '^todo$'
}

# --restore: hardlink the saved win32 artifacts back over the (native-clobbered)
# ones, then exit. Kept separate so it can run long after the build.
if [ "${1:-}" = --restore ]; then
    [ -d "$BAK" ] || { echo "test-xd-network.sh: no backup at $BAK" >&2; exit 1; }
    for d in "$BAK"/*; do
        [ -e "$d" ] || continue
        b=$(basename "$d")
        rm -rf "${XD_DIR:?}/$b"
        cp -al "$d" "$XD_DIR/$b"
        echo "restored: $b"
    done
    echo "test-xd-network.sh: restored XD artifacts from $BAK"
    exit 0
fi

# Decide what to forward. --no-cross-compile is the point of this wrapper (build
# openssl for the host), so it is forwarded by default; --cross-compile flips it.
# Everything else this script does not itself consume -- crucially --no-docker --
# passes straight through to run-xd.sh, so a plain run builds in the image while
# `test-xd-network.sh --no-docker` builds on the host.
cross_fwd=--no-cross-compile
passthru=""
for a in "$@"; do
    case "$a" in
        --cross-compile) cross_fwd=--cross-compile ;;
        *) passthru="${passthru:+$passthru }$a" ;;
    esac
done

# Native build clobbers win32 artifacts -> back them up first (idempotent: only
# if no backup yet, so re-runs keep the ORIGINAL win32 state, not a native one).
if [ "$cross_fwd" = --no-cross-compile ] && [ ! -d "$BAK" ]; then
    mkdir -p "$BAK"
    # It belongs to the invoking user, also under sudo (see wine.md).
    if [ "$(id -u)" -eq 0 ] && [ -n "${SUDO_UID:-}" ]; then
        chown "$SUDO_UID:${SUDO_GID:-$SUDO_UID}" "$BAK"
    fi
    for b in $(ignored_entries); do
        [ -e "$XD_DIR/$b" ] || continue
        cp -al "$XD_DIR/$b" "$BAK/$b"
        echo "backed up: $b"
    done
    echo "test-xd-network.sh: win32 artifacts saved to $BAK (restore with --restore)"
fi

# shellcheck disable=SC2086  # $passthru / forwarded flags are intentionally split.
exec "$SCRIPT_DIR/run-xd.sh" --project "$target" $cross_fwd $passthru
