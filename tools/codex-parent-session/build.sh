#!/usr/bin/env bash
set -euo pipefail
source_dir=$(cd "$(dirname "$0")" && pwd)
cache_root="${XDG_CACHE_HOME:-$HOME/.cache}/agent-tools"
build_dir=$(mktemp -d "${TMPDIR:-/tmp}/codex-parent-build.XXXXXXXX")
trap 'rm -rf -- "$build_dir"' EXIT
mkdir -p "$cache_root/codex-parent-session"
qmake=${CODEX_QMAKE:-${XD_ROOT:-$HOME/projects/xd}/bin/qmake}
if [[ ! -x "$qmake" ]]; then
    qmake=$(command -v qmake) || { echo 'qmake not found' >&2; exit 1; }
fi
spec=()
case $(uname -s) in
    Linux) spec=(-spec linux-g++) ;;
    Darwin) spec=(-spec macx-clang) ;;
esac
cd "$build_dir"
"$qmake" "${spec[@]}" "$source_dir/codex-parent-session.pro" CONFIG+=qt_static
make -j2
install -m 755 codex-parent-session "$cache_root/codex-parent-session/codex-parent-session.new.$$"
mv -f "$cache_root/codex-parent-session/codex-parent-session.new.$$" \
    "$cache_root/codex-parent-session/codex-parent-session"
