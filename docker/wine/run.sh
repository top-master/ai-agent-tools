#!/bin/bash
# Run a Windows binary under Wine in the wine image, FORWARDING (bind-mounting)
# any host paths it needs -- so nothing is hardcoded. Wine is a Win32 compat
# layer, not an emulator.
#
#   ./run.sh --run=<abs/path.exe> [--forward=<path>]... [--mingw] [--auth] [-- <exe args>]
#   short forms:  -r=<exe>   -f=<path>
#
# Each --forward path is bind-mounted at the SAME path inside the container (so
# absolute paths resolve identically), and every forwarded DIRECTORY is added to
# WINEPATH so Wine finds any DLLs in it (e.g. XD's bin/ + lib/ Qt DLLs). --mingw
# selects the `wine-mingw` image variant, and also puts that image's MinGW
# runtime DLLs (libstdc++, libgcc, winpthread) on WINEPATH, just like the
# toolchain's bin dir on PATH does on a Windows machine. --auth runs the exe under xvfb-run, a
# virtual display (it needs the image's xauth), so GUI-touching QtTest binaries
# work headlessly; without it the exe runs straight under wine, which is all a
# console test needs.
#
# Docker access: uses $DOCKER (default `docker`); set DOCKER="sudo docker" if
# your user needs sudo to reach the daemon.
set -euo pipefail
cd "$(dirname "$0")"

DOCKER="${DOCKER:-docker}"
image="agent-tools:wine"
# The container runs as the invoking user, also under sudo (SUDO_UID and
# SUDO_GID name that user then), so whatever the exe writes into a forwarded
# dir belongs to that user, never root.
owner_uid=${SUDO_UID:-$(id -u)}
owner_gid=${SUDO_GID:-$(id -g)}
mingw_rt=0
auth=0
exe=""
forwards=()
extra=()

abspath() { case "$1" in /*) printf '%s\n' "$1";; *) printf '%s\n' "$(cd "$(dirname "$1")" && pwd)/$(basename "$1")";; esac; }

while [ $# -gt 0 ]; do
  case "$1" in
    --run=*|-r=*)     exe="${1#*=}"; shift ;;
    --run|-r)         [ $# -ge 2 ] || { echo "$1 needs a value" >&2; exit 2; }; exe="$2"; shift 2 ;;
    --forward=*|-f=*) forwards+=("${1#*=}"); shift ;;
    --forward|-f)     [ $# -ge 2 ] || { echo "$1 needs a value" >&2; exit 2; }; forwards+=("$2"); shift 2 ;;
    --mingw)          image="agent-tools:wine-mingw"; mingw_rt=1; shift ;;
    --auth)           auth=1; shift ;;
    --)               shift; extra=("$@"); break ;;
    -h|--help)        sed -n '2,19p' "$0"; exit 0 ;;
    *) echo "unknown arg: '$1'" >&2; exit 2 ;;
  esac
done

[ -n "$exe" ] || { echo "error: --run=<path-to.exe> is required" >&2; exit 2; }
exe="$(abspath "$exe")"
# A missing bind-mount source is created by the Docker daemon, owned by root,
# hence a path that is not there yet stops the run instead.
[ -e "$exe" ] || { echo "error: exe not found on host: $exe" >&2; exit 2; }

# Bind-mount the exe's dir + every forwarded path at the SAME absolute path.
mounts=(-v "$(dirname "$exe")":"$(dirname "$exe")")
fwd_dirs=""
for p in "${forwards[@]}"; do
  ap="$(abspath "$p")"
  [ -e "$ap" ] || { echo "error: --forward path not found on host: $ap" >&2; exit 2; }
  mounts+=(-v "$ap":"$ap")
  [ -d "$ap" ] && fwd_dirs="${fwd_dirs:+$fwd_dirs:}$ap"
done

echo ">> wine-running: $exe   (image: $image; forwards: ${forwards[*]:-none})"
# Inside the container: convert each forwarded dir to a Windows path for WINEPATH
# (Wine's DLL search path), then run the exe, under Xvfb with --auth.
display=()
[ "$auth" -eq 1 ] && display=(xvfb-run -a)
$DOCKER run --rm \
  --user "$owner_uid:$owner_gid" \
  -e HOME=/tmp/wine-home \
  -e WINEPREFIX=/tmp/wine-home/.wine \
  "${mounts[@]}" \
  -e WINEDEBUG=-all \
  -e FWD_DIRS="$fwd_dirs" \
  -e MINGW_RT="$mingw_rt" \
  -e EXE="$exe" \
  "$image" \
  ${display[@]+"${display[@]}"} bash -lc '
      # Wine keeps its config (WINEPREFIX) only in a dir its user owns; that
      # user owns neither the image default under /opt nor /tmp itself, hence
      # a HOME (holding the WINEPREFIX) made by that user.
      mkdir -p "$HOME"
      wp=""
      IFS=":"
      dirs=$FWD_DIRS
      if [ "$MINGW_RT" = 1 ]; then
          # Each cross compiler names where its own runtime DLLs live.
          for cxx in x86_64-w64-mingw32-g++ i686-w64-mingw32-g++; do
              command -v "$cxx" >/dev/null 2>&1 || continue
              for dll in libstdc++-6.dll libwinpthread-1.dll; do
                  f=$("$cxx" -print-file-name="$dll")
                  [ -f "$f" ] && dirs="$dirs:$(dirname "$f")"
              done
          done
      fi
      for d in $dirs; do
          [ -d "$d" ] && wp="${wp:+$wp;}$(winepath -w "$d" 2>/dev/null || printf "%s" "$d")"
      done
      export WINEPATH="$wp"
      exec wine "$EXE" "$@"
  ' _ "${extra[@]}"
