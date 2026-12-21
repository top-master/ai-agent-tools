#!/bin/sh
# Shared architecture checks for the Wine image and the host Fil-C installation.
filc_arch() {
    case "$1" in
        x86_64|amd64) echo amd64 ;;
        aarch64|arm64) echo arm64 ;;
        i386|i486|i586|i686|386) echo 386 ;;
        *) echo "$1" ;;
    esac
}

filc_image_arch() {
    $DOCKER image inspect --format '{{.Architecture}}' "$1"
}

filc_same_arch() {
    [ "$(filc_arch "$(uname -m)")" = "$(filc_arch "$1")" ]
}

filc_ensure_host() {
    [ -x /opt/fil/bin/filcc ] && return 0
    filc_repo=$HOME/projects/fil-c-light
    if [ ! -e "$filc_repo" ]; then
        mkdir -p "$HOME/projects" || return 1
        git clone -- https://github.com/top-master/fil-c-light.git "$filc_repo" >&2 || return 1
    fi
    filc_root=$(git -C "$filc_repo" rev-parse --show-toplevel 2>/dev/null) || {
        echo "Not a Fil-C-Light checkout: $filc_repo" >&2; return 1;
    }
    filc_origin=$(git -C "$filc_repo" remote get-url origin 2>/dev/null) || return 1
    case "$filc_origin" in
        */top-master/fil-c-light|*/top-master/fil-c-light.git|*:top-master/fil-c-light|*:top-master/fil-c-light.git) ;;
        *) echo "Not a Fil-C-Light checkout: $filc_repo" >&2; return 1 ;;
    esac
    [ "$filc_root" = "$(cd "$filc_repo" && pwd -P)" ] && [ -f "$filc_repo/build.sh" ] || {
        echo "Not a Fil-C-Light checkout: $filc_repo" >&2; return 1;
    }
    (cd "$filc_repo" && bash ./build.sh --no-build --install) >&2 || return 1
    [ -x /opt/fil/bin/filcc ] || {
        echo 'Fil-C-Light did not install /opt/fil/bin/filcc' >&2; return 1;
    }
}

filc_forward() {
    local_arch=$(filc_image_arch "$1") || return 1
    if filc_same_arch "$local_arch"; then
        filc_ensure_host || return 1
        echo /opt/fil:/opt/fil:ro
    else
        installed=$($DOCKER image inspect --format '{{ index .Config.Labels "agent-tools.filc" }}' "$1") || return 1
        [ "$installed" = 1 ] || {
            echo "Fil-C is missing from image $1; build it with wine.sh --filc" >&2
            return 1
        }
    fi
}
