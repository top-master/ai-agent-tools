#!/bin/bash
# Manage the Wine docker image (debian:12-slim + 32-bit Wine). Wine RUNS Windows
# binaries on Linux -- no emulator. This is the only script that builds; run.sh
# only runs.
#
# Build ONCE and reuse: with no flags this builds the image only if it is not
# already present, then leaves it in place for every later run. Do NOT delete it
# as part of a normal flow -- `--delete` exists for cleanup but should stay
# uncalled so agents keep reusing the one image.
#
#   ./wine.sh              build if missing (reuse if present) -> agent-tools:wine
#   ./wine.sh --mingw      same, with the MinGW cross-compiler -> agent-tools:wine-mingw
#   ./wine.sh --php        add PHP and common extensions
#   ./wine.sh --filc       forward host Fil-C, or install it for a foreign image
#   ./wine.sh --install=<package>  add a package (repeatable)
#   ./wine.sh --name=<image>       select an image name
#
# Cross toolchain (with --mingw): clang by DEFAULT -- it accepts MSVC SEH
# (__try/__except) that gcc-mingw rejects. `--gcc` (alias `--GCC`) keeps the plain
# gcc-mingw toolchain instead. A clang image still installs gcc-mingw (for its
# sysroot/libstdc++) and can switch to gcc per-run via run-xd.sh --gcc.
#   ./wine.sh --force      rebuild even if it already exists
#   ./wine.sh --export     build if missing, then archive it (docker export|bzip2)
#   ./wine.sh --delete     remove the image (cleanup only; normally never called)
#
# Arch (default 64-bit) -- selects BOTH the wine runtime and (with --mingw) the
# MinGW cross-compiler, so the image RUNS the arch it BUILDS:
#   --64bit / --x86-64        include 64-bit (wine64 + g++-mingw-w64-x86-64) [default]
#   --32bit / --i686 / --x86  include 32-bit (wine32:i386 + g++-mingw-w64-i686)
#   --no-64bit / --no-x86-64  drop 64-bit
#   --no-32bit / --no-i686 / --no-x86   drop 32-bit
# Default is 64-bit only; pass --32bit to also add 32-bit, or --no-64bit for a
# 32-bit-only image. A 64-bit (win64) image also RUNS 32-bit .exe via WoW64.
# Each MinGW arch is ~0.4-0.5 GB. Dropping both is refused. A rebuild (--force)
# keeps the same tag but changes what it contains, so note which arch(es) an
# existing image was built with.
#
# --export writes <dir>/agent-tools-wine[-mingw].image.tar.bz2 (dir defaults to
# ~/projects/docker-images), reloadable with:
#     bunzip2 -c <file> | docker import - agent-tools:wine
#
# Docker access: uses $DOCKER (default `docker`); set DOCKER="sudo docker" if
# your user needs sudo to reach the daemon.
set -euo pipefail
cd "$(dirname "$0")"

with_mingw=0
with_php=0
with_filc=0
extra_packages=()
custom_name=
force=0
do_export=0
do_delete=0
default_mingw=clang   # cross toolchain: clang (default, does MSVC SEH) or gcc
arch_x86_64=1    # default: 64-bit
arch_i686=0
with_nasm=1      # nasm assembler: installed by default; --no-asm / --no-nasm drops it
export_dir="$HOME/projects/docker-images"
while [ "$#" -gt 0 ]; do
  arg=$1
  case "$arg" in
    --mingw)     with_mingw=1 ;;
    --php)       with_php=1 ;;
    --filc)      with_filc=1 ;;
    --name=*)    custom_name=${arg#--name=}; [ -n "$custom_name" ] || { echo '--name requires an image name' >&2; exit 2; } ;;
    --name)      [ "$#" -ge 2 ] && [ -n "$2" ] || { echo '--name requires an image name' >&2; exit 2; }; shift; custom_name=$1 ;;
    --install=*) extra_packages+=("${arg#--install=}") ;;
    --install)   [ "$#" -ge 2 ] || { echo '--install requires a package name' >&2; exit 2; }; shift; extra_packages+=("$1") ;;
    --force|--rebuild) force=1 ;;
    --export)    do_export=1 ;;
    --export=*)  do_export=1; export_dir="${arg#--export=}" ;;
    --delete|--rm) do_delete=1 ;;
    --gcc|--GCC)                    default_mingw=gcc ;;
    --clang|--CLANG)                default_mingw=clang ;;
    # nasm is installed by default (perlasm can emit NASM syntax for x86/x86_64,
    # and some asm toolchains prefer it); these drop it.
    --no-ASM|--no-asm|--no-nasm)    with_nasm=0 ;;
    --64bit|--x86-64)               arch_x86_64=1 ;;
    --32bit|--i686|--x86)           arch_i686=1 ;;
    --no-x86-64|--no-64bit)         arch_x86_64=0 ;;
    --no-i686|--no-x86|--no-32bit)  arch_i686=0 ;;
    -h|--help)   sed -n '2,31p' "$0"; exit 0 ;;
    *) echo "unknown arg: '$arg' (see $0 --help)" >&2; exit 2 ;;
  esac
  shift
done

for package in "${extra_packages[@]}"; do
  [[ "$package" =~ ^[a-zA-Z0-9][a-zA-Z0-9+.-]*(:[a-zA-Z0-9-]+)?$ ]] || {
    echo "wine.sh: invalid package name: $package" >&2; exit 2;
  }
done

# Refuse dropping both arches -- that would install neither wine nor a compiler.
if [ "$arch_x86_64" = 0 ] && [ "$arch_i686" = 0 ]; then
  echo "wine.sh: cannot drop both arches (--no-32bit with --no-64bit)" >&2
  exit 2
fi

tag="agent-tools:wine"; [ "$with_mingw" = 1 ] && tag="agent-tools:wine-mingw"
[ -z "$custom_name" ] || tag=$custom_name
DOCKER="${DOCKER:-docker}"
. ./filc.sh

image_exists() { $DOCKER image inspect "$tag" >/dev/null 2>&1; }

# --delete: cleanup only. Kept available but not part of the normal flow.
if [ "$do_delete" = 1 ]; then
  echo ">> deleting image '$tag' ..."
  $DOCKER image rm -f "$tag" >/dev/null 2>&1 || true
  echo ">> deleted (rebuild later with: $0${with_mingw:+ --mingw})"
  exit 0
fi

# Build once; reuse thereafter.
installed_php=$($DOCKER image inspect --format '{{ index .Config.Labels "agent-tools.php" }}' "$tag" 2>/dev/null || true)
installed_filc=$($DOCKER image inspect --format '{{ index .Config.Labels "agent-tools.filc" }}' "$tag" 2>/dev/null || true)
image_arch=$($DOCKER image inspect --format '{{.Architecture}}' "$tag" 2>/dev/null || true)
if [ -z "$image_arch" ]; then
  image_arch=${DOCKER_DEFAULT_PLATFORM:-}
  image_arch=${image_arch##*/}
  [ -n "$image_arch" ] || image_arch=$($DOCKER info --format '{{.Architecture}}')
fi
install_filc=0
if [ "$with_filc" = 1 ]; then
  if filc_same_arch "$image_arch"; then
    filc_ensure_host
  else
    install_filc=1
  fi
fi
installed_packages=$($DOCKER image inspect --format '{{ index .Config.Labels "agent-tools.packages" }}' "$tag" 2>/dev/null || true)
[ "$installed_packages" = '<no value>' ] && installed_packages=""
packages_to_install="$installed_packages"
for package in "${extra_packages[@]}"; do
  case " $packages_to_install " in
    *" $package "*) ;;
    *) packages_to_install="${packages_to_install:+$packages_to_install }$package" ;;
  esac
done
if image_exists && [ "$force" = 0 ] \
  && { [ "$with_php" = 0 ] || [ "$installed_php" = 1 ]; } \
  && { [ "$install_filc" = 0 ] || [ "$installed_filc" = 1 ]; } \
  && [ "$installed_packages" = "$packages_to_install" ]; then
  echo ">> '$tag' already built -- reusing (pass --force to rebuild)."
else
  [ "$installed_php" = 1 ] && with_php=1
  if [ "$installed_filc" = 1 ] && ! filc_same_arch "$image_arch"; then install_filc=1; fi
  echo ">> building '$tag' (mingw=$with_mingw toolchain=$default_mingw x86_64=$arch_x86_64 i686=$arch_i686) ..."
  DOCKER_BUILDKIT=0 $DOCKER build --platform "linux/$image_arch" -t "$tag" \
    --build-arg "WITH_MINGW=$with_mingw" \
    --build-arg "WITH_PHP=$with_php" \
    --build-arg "WITH_FILC=$install_filc" \
    --build-arg "FILC_VERSION=${FILC_LIGHT_VERSION:-0.686}" \
    --build-arg "FILC_RELEASE_URL=${FILC_LIGHT_RELEASE_URL:-https://github.com/top-master/fil-c-llvm/releases/latest/download}" \
    --build-arg "EXTRA_PACKAGES=$packages_to_install" \
    --label "agent-tools.php=$with_php" \
    --label "agent-tools.filc=$install_filc" \
    --label "agent-tools.packages=$packages_to_install" \
    --build-arg "WITH_NASM=$with_nasm" \
    --build-arg "DEFAULT_MINGW=$default_mingw" \
    --build-arg "ARCH_X86_64=$arch_x86_64" \
    --build-arg "ARCH_I686=$arch_i686" \
    -f Dockerfile .
  echo ">> built '$tag'"
fi

# --export: archive the image with docker export | bzip2 (xkalq-server style), so
# it can be reloaded even if the base image or apt packages ever disappear.
if [ "$do_export" = 1 ]; then
  mkdir -p "$export_dir"
  out="$(printf '%s' "$tag" | tr '/:' '__').image.tar.bz2"
  echo ">> archiving '$tag' -> $export_dir/$out ..."
  cid="$($DOCKER create "$tag")"
  $DOCKER export "$cid" | bzip2 > "$export_dir/$out"
  $DOCKER rm -f "$cid" >/dev/null
  echo ">> archived: $export_dir/$out"
  echo "   reload with:  bunzip2 -c $export_dir/$out | $DOCKER import - $tag"
fi
