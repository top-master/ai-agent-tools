#!/usr/bin/env bash
set -euo pipefail

wine_dir=$(cd "$(dirname "$0")" && pwd)
client_dir=${CLIENT_WINDOWS_DIR:-"$HOME/projects/vpnbackend/client-windows"}
real_server=
ipv6=0
while [ "$#" -gt 0 ]; do
    case "$1" in
        --real|--server) [ "$#" -ge 2 ] || { echo "$1 requires an address" >&2; exit 2; }; real_server=$2; shift 2 ;;
        --real=*|--server=*) real_server=${1#*=}; shift ;;
        --client) [ "$#" -ge 2 ] || { echo "$1 requires a path" >&2; exit 2; }; client_dir=$2; shift 2 ;;
        --client=*) client_dir=${1#*=}; shift ;;
        --ipv6) ipv6=1; shift ;;
        --no-ipv6) ipv6=0; shift ;;
        *) echo "Unknown option: $1" >&2; exit 2 ;;
    esac
done
client_dir=$(cd "$client_dir" && pwd)
backend_dir=$(cd "$client_dir/.." && pwd)
workspace=$(cd "$backend_dir/.." && pwd)
xd_dir=$(cd "${XD_DIR:-$workspace/xd}" && pwd)

sync_tool=${SYNCTOOL_BIN:-}
if [ -z "$sync_tool" ]; then
    sync_build=$(cd "$backend_dir/server-xray/tool" && ./build.sh --static --debug --get=build-dir)
    sync_tool="$sync_build/bin/SyncTool"
fi
[ -x "$sync_tool" ] || { echo "SyncTool is missing: $sync_tool" >&2; exit 1; }
sync_tool=$(realpath "$sync_tool")

runtime=$(mktemp -d "$workspace/.wine-runtime.XXXXXXXX")
project=$(mktemp "$client_dir/.wine-reality-XXXXXXXX.pro")
cleanup() { rm -f "$project"; rm -r "$runtime"; }
trap cleanup EXIT

# The forwarded host tool can depend on a newer libc than the Wine image.
# Carry its loader and resolved libraries so it runs with its own host runtime.
mkdir "$runtime/lib"
mkdir -p "$runtime/plugins/platforms" "$runtime/plugins/sqldrivers"
cp -L "$xd_dir/plugins/platforms/qwindowsdE.dll" "$runtime/plugins/platforms/"
cp -L "$xd_dir/plugins/sqldrivers/qsqlitedE.dll" "$runtime/plugins/sqldrivers/"
loader=$(readelf -l "$sync_tool" | sed -n 's/.*Requesting program interpreter: \([^]]*\).*/\1/p')
[ -n "$loader" ] || { echo "SyncTool has no dynamic loader: $sync_tool" >&2; exit 1; }
loader_forward=()
case "$loader" in
    /lib/*|/lib64/*|/usr/lib/*)
        cp -L "$loader" "$runtime/lib/loader"
        ldd "$sync_tool" > "$runtime/dependencies"
        if grep -q 'not found' "$runtime/dependencies"; then
            cat "$runtime/dependencies" >&2
            exit 1
        fi
        while read -r name path; do
            cp -L "$path" "$runtime/lib/$name"
        done < <(awk '$2 == "=>" && $3 ~ /^\// {print $1, $3}' "$runtime/dependencies")
        cat > "$runtime/SyncTool" <<WRAPPER
#!/bin/sh
exec "$runtime/lib/loader" --library-path "$runtime/lib" "$sync_tool" "\$@"
WRAPPER
        chmod +x "$runtime/SyncTool"
        sync_for_test="$runtime/SyncTool"
        ;;
    *)
        loader_forward+=("--forward=$(dirname "$loader")")
        sync_for_test=$sync_tool
        ;;
esac

cat > "$project" <<'PRO'
TEMPLATE = subdirs
SUBDIRS += softether shared_features controller service bundle tests
softether.file = 3rdParty/SoftEther/SoftEther.pro
shared_features.file = 3rdParty/shared-features/shared-features.pro
shared_features.depends = softether
controller.file = 3rdParty/client-controller/client-controller.pro
controller.depends = shared_features
service.file = 3rdParty/client-service/client-service.pro
service.depends = shared_features
bundle.file = 3rdParty/file-bundle/file-bundle.pro
bundle.depends = service
tests.file = test/test.pro
tests.depends = controller bundle
PRO
"$wine_dir/run-xd.sh" --xd="$xd_dir" --project "$project" --build --no-32bit \
    | tee "$runtime/build.log"
build_dir=$(awk '/^Build directory:$/ {getline; sub(/^[[:space:]]+/, ""); print; exit}' "$runtime/build.log")
[ -n "$build_dir" ] || { echo "Could not determine the build directory" >&2; exit 1; }
runner="$build_dir/bin/app-test-runner.exe"
[ -f "$runner" ] || { echo "Missing test runner: $runner" >&2; exit 1; }
for library in "$xd_dir/bin/Qt5GuidE.dll" \
    "$xd_dir/lib/openssl/debug/"{libeay32,ssleay32}.dll; do
    destination="$build_dir/bin/${library##*/}"
    if ! cmp -s "$library" "$destination"; then
        cp -L "$library" "$runtime/${library##*/}"
        mv -f "$runtime/${library##*/}" "$destination"
    fi
done

arguments=()
if [ "$ipv6" = 1 ]; then
    arguments+=(--ipv6)
fi
if [ -n "$real_server" ]; then
    arguments+=("--env=XRAY_TEST_REAL=$real_server")
fi
if [ -n "${XRAY_BIN:-}" ]; then
    xray_bin=$(realpath "$XRAY_BIN")
    arguments+=("--forward=$(dirname "$xray_bin")" "--env=XRAY_BIN=$xray_bin")
fi
"$wine_dir/run.sh" --mingw --php --auth \
    --run="$runner" \
    --forward="$workspace" --forward="$xd_dir/bin" --forward="$xd_dir/lib" \
    --forward="$xd_dir/plugins/platforms" --forward="$(dirname "$sync_tool")" \
    --env="XRAY_TEST_ROOT=$backend_dir" --env="XRAY_TEST_SYNCTOOL=$sync_for_test" \
    --env="QT_PLUGIN_PATH=Z:$runtime/plugins" \
    --env="QT_QPA_PLATFORM_PLUGIN_PATH=Z:$runtime/plugins/platforms" \
    "${loader_forward[@]}" "${arguments[@]}" -- --reality
