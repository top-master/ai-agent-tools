#!/usr/bin/env bash
# free-disk.sh -- frees disk space: logs, caches, old kernels and Claude Code
# versions, build output, and on request whole toolsets (PHP, Rust).
#
# Each kind of space is one action with an `--<action>` and a `--no-<action>`
# option. The actions on by default free what is rebuilt or fetched again on
# demand; the others (`--php`, `--rust`) remove something that stops working.
#
# Usage:
#   free-disk.sh [--only] [--[no-]<action>]...
#   free-disk.sh --help
#
# Actions (default in brackets):
#   --journal     [on]  cap systemd's journal at 10 MB (`JOURNAL_MAX`) and
#                       remove the logs that exist: the archived journal, the
#                       rotated files under /var/log, and the content of every
#                       other file there.
#   --apt         [on]  empty apt's package cache (/var/cache/apt).
#   --kernels     [on]  purge every kernel but the running one and the newest,
#                       and remove the module folders no package owns.
#   --firmware    [on in a virtual machine, else off]  purge linux-firmware,
#                       which a virtual machine does not use.
#   --claude      [on]  remove the Claude Code versions that neither
#                       ~/.local/bin/claude names nor a process uses.
#   --codex       [on]  remove the Codex releases that neither a package's
#                       `current` link names nor a process uses, and Codex's
#                       caches no process holds open; ~/.codex/auth.json and
#                       the rest of ~/.codex stay.
#   --tmp         [on]  remove the user's entries of /tmp that no process
#                       uses, unchanged for `TMP_IDLE_MINUTES`, holding no
#                       socket, other than the ones `tmp_kept` names.
#   --rustup      [on]  remove rustup's downloads, temporary files and the
#                       toolchains' documentation; Rust keeps working.
#   --rust        [off] remove Rust itself: ~/.rustup and ~/.cargo.
#   --fil-c       [on]  (alias --filc) remove Fil-C-Light's build folders and
#                       its compiler sources checkout (see `filc_paths`); a
#                       checkout with work not on its remote is kept.
#   --vpn         [on]  remove the intermediate Rust build output of
#                       vpnbackend's xray engine (its clear-cache.sh).
#   --php         [off] purge PHP; PHP stops working.
#
# `--only` turns every action off, wherever it stands; then only the actions
# the other options name run (`--only --php` purges PHP alone). Otherwise a
# later option overrides an earlier one.
#
# Root (default --sudo in brackets):
#   --sudo            [on]  re-run through sudo when not root, which asks for
#                           the password once for all actions.
#   --sudo=<password> the same, with sudo given <password> instead of asking.
#   --no-sudo               run as the user: the actions that need root
#                           (`ROOT_ACTIONS`) are skipped, and say so.
# The paths under a home folder are those of the user who ran sudo.

set -uo pipefail

# The most disk space the journal may take.
JOURNAL_MAX=10M

# The journald.conf drop-in that holds the cap.
JOURNAL_DROP_IN=/etc/systemd/journald.conf.d/50-free-disk.conf

# The minutes an entry of /tmp stays unchanged before `--tmp` may remove it;
# hence a run that is about to use its folder again keeps it.
TMP_IDLE_MINUTES=60

# The actions, in the order they run.
ACTIONS="journal apt kernels firmware claude codex tmp rustup rust fil-c vpn
    php"

# The actions that change the system, hence need root.
ROOT_ACTIONS="journal apt kernels firmware php"

usage() {
    sed -n '2,/^$/p' "$0" | sed 's/^# \{0,1\}//'
}

# Prints the free space of the root file system.
free_space() {
    df -h --output=avail / | tail -1 | tr -d ' '
}

# Runs <command> as the user who ran sudo, for the files under their home.
as_user() {
    if [ "$(id -u)" = 0 ]; then
        runuser -u "$USER_NAME" -- "$@"
    else
        "$@"
    fi
}

# Caps the journal (a drop-in, applied by restarting journald), then removes
# the logs that exist: the archived journal files (the active ones are rotated
# first, hence they become archived too), the rotated files under /var/log,
# and the content of every other file there. Truncating keeps each file a
# program still writes to.
run_journal() {
    local want
    want="$(printf '[Journal]\nSystemMaxUse=%s\nSystemMaxFileSize=%s\nRuntimeMaxUse=%s\nRuntimeMaxFileSize=%s\n' \
        "$JOURNAL_MAX" "$JOURNAL_MAX" "$JOURNAL_MAX" "$JOURNAL_MAX")"
    if [ "$(cat "$JOURNAL_DROP_IN" 2>/dev/null)" != "$want" ]; then
        mkdir -p "$(dirname "$JOURNAL_DROP_IN")"
        printf '%s\n' "$want" > "$JOURNAL_DROP_IN"
        systemctl restart systemd-journald
    fi
    journalctl --rotate > /dev/null 2>&1
    journalctl --vacuum-time=1s > /dev/null 2>&1
    find /var/log -path /var/log/journal -prune -o -type f \
        \( -name '*.gz' -o -name '*.xz' -o -name '*.zst' -o -name '*.old' \
           -o -regex '.*\.[0-9]+' -o -regex '.*\.[0-9]+\.log' \) -print0 \
        | xargs -0 -r rm -f --
    find /var/log -path /var/log/journal -prune -o -type f -size +0 -print0 \
        | xargs -0 -r truncate -s 0 --
    echo "journal: capped at $JOURNAL_MAX; existing logs removed"
}

run_apt() {
    apt-get clean
    echo "apt: package cache emptied"
}

# Purges the kernel packages of every version but the running one and the
# newest installed, then removes the module folders that no package owns.
run_kernels() {
    local running newest versions version pkgs dir
    running="$(uname -r)"
    versions="$(dpkg-query -W -f '${db:Status-Abbrev} ${Package}\n' 'linux-image-[0-9]*' 2>/dev/null \
        | awk '$1 ~ /^ii/ {sub(/^linux-image-/, "", $2); print $2}' | sort -V)"
    newest="$(printf '%s\n' "$versions" | tail -1)"
    pkgs=""
    for version in $versions; do
        if [ "$version" = "$running" ] || [ "$version" = "$newest" ]; then
            continue
        fi
        pkgs="$pkgs $(dpkg-query -W -f '${db:Status-Abbrev} ${Package}\n' "linux-*-${version%-*}*" 2>/dev/null \
            | awk '$1 ~ /^ii/ {print $2}' | tr '\n' ' ')"
    done
    if [ -n "${pkgs// /}" ]; then
        # shellcheck disable=SC2086
        DEBIAN_FRONTEND=noninteractive apt-get purge -y $pkgs
    fi
    for dir in /usr/lib/modules/*/; do
        dir="${dir%/}"
        if [ "${dir##*/}" != "$running" ] && ! dpkg -S "$dir" > /dev/null 2>&1; then
            rm -rf -- "$dir"
        fi
    done
    if [ -n "$newest" ] && [ "$newest" != "$running" ]; then
        echo "kernels: kept $running and $newest"
    else
        echo "kernels: kept $running"
    fi
}

run_firmware() {
    DEBIAN_FRONTEND=noninteractive apt-get purge -y linux-firmware
    echo "firmware: linux-firmware purged"
}

# Lists in `PATHS_IN_USE`, once per run, every path a process uses: the
# program it runs, its working folder, and each file it holds open or maps.
# As root it sees every process; else only the user's own.
load_paths_in_use() {
    local pid
    if [ -n "${PATHS_IN_USE+set}" ]; then
        return 0
    fi
    PATHS_IN_USE="$(for pid in /proc/[0-9]*; do
        readlink "$pid/exe" "$pid/cwd" "$pid"/fd/* 2>/dev/null
        awk 'NF >= 6 && $6 ~ /^\// {print $6}' "$pid/maps" 2>/dev/null
    done | sed 's/ (deleted)$//' | sort -u)"
}

# Tells whether a process uses <path> or anything under it (see
# `load_paths_in_use`).
in_use() {   # $1 = path
    load_paths_in_use
    printf '%s\n' "$PATHS_IN_USE" | awk -v p="$1" \
        '$0 == p || index($0, p "/") == 1 {found = 1; exit} END {exit !found}'
}

# Removes each Claude Code version that neither the `claude` launcher names
# nor a running process uses.
run_claude() {
    local versions="$USER_HOME/.local/share/claude/versions" keep dir
    if [ ! -d "$versions" ]; then
        echo "claude: no versions folder"
        return 0
    fi
    keep="$(readlink -f "$USER_HOME/.local/bin/claude" 2>/dev/null)"
    for dir in "$versions"/*; do
        if [ "$dir" != "$keep" ] && ! in_use "$dir"; then
            rm -rf -- "$dir"
            echo "claude: removed ${dir##*/}"
        fi
    done
}

# Removes the Codex releases of each package (`~/.codex/packages/<name>`)
# that neither its `current` link names nor a process uses, skipping a
# package whose install lock a running install holds; then the caches that no
# process holds open. The login (`auth.json`) and the sessions stay.
run_codex() {
    local codex="$USER_HOME/.codex" package keep release path
    if [ ! -d "$codex" ]; then
        echo "codex: not installed"
        return 0
    fi
    for package in "$codex"/packages/*/; do
        package="${package%/}"
        if [ -e "$package/install.lock" ] \
            && ! flock -n "$package/install.lock" true 2>/dev/null
        then
            echo "codex: kept ${package##*/}, which an install holds"
            continue
        fi
        keep="$(readlink -f "$package/current" 2>/dev/null)"
        for release in "$package"/releases/*; do
            if [ -d "$release" ] && [ "$release" != "$keep" ] \
                && ! in_use "$release"
            then
                rm -rf -- "$release"
                echo "codex: removed ${package##*/} ${release##*/}"
            fi
        done
    done
    for path in "$codex"/cache/* "$codex/models_cache.json"; do
        if [ -e "$path" ] && ! in_use "$path"; then
            rm -rf -- "$path"
            echo "codex: removed ${path#"$codex"/}"
        fi
    done
}

# Tells whether `--tmp` always keeps the entry <name> of /tmp: a hidden one
# (the X11 and ICE sockets), a service's private folder, and the runtime
# folders of tools that make them once and expect them while they run
# (Claude Code, Codex, D-Bus, tmux, ssh, and Qt's `runtime-<user>`).
tmp_kept() {   # $1 = name
    case "$1" in
        .*|systemd-private-*|snap-private-tmp) return 0 ;;
        claude-*|cc-*|codex-*|dbus-*|tmux-*|ssh-*|runtime-*) return 0 ;;
    esac
    return 1
}

# Removes each entry of /tmp that the user owns and no longer needs: no
# process uses it, nothing in it changed for `TMP_IDLE_MINUTES`, and it holds
# no socket, which a running service listens on.
run_tmp() {
    local entry name count=0
    for entry in /tmp/*; do
        name="${entry##*/}"
        if [ ! -e "$entry" ] && [ ! -L "$entry" ]; then
            continue
        fi
        if tmp_kept "$name" \
            || [ "$(stat -c %U "$entry" 2>/dev/null)" != "$USER_NAME" ] \
            || [ -n "$(find "$entry" -mmin "-$TMP_IDLE_MINUTES" -print -quit \
                2>/dev/null)" ] \
            || [ -n "$(find "$entry" -type s -print -quit 2>/dev/null)" ] \
            || in_use "$entry"
        then
            continue
        fi
        rm -rf -- "$entry"
        count=$((count + 1))
    done
    echo "tmp: removed $count entries"
}

run_rustup() {
    local rustup="$USER_HOME/.rustup"
    if [ ! -d "$rustup" ]; then
        echo "rustup: not installed"
        return 0
    fi
    rm -rf -- "$rustup"/downloads/* "$rustup"/tmp/* "$rustup"/toolchains/*/share/doc
    echo "rustup: downloads, temporary files and documentation removed"
}

run_rust() {
    rm -rf -- "$USER_HOME/.rustup" "$USER_HOME/.cargo"
    echo "rust: ~/.rustup and ~/.cargo removed"
}

# Prints the Fil-C-Light paths `--fil-c` removes: the build folders, the links
# to them, and the compiler sources checkout with its git folder.
filc_paths() {
    printf '%s\n' \
        "$USER_HOME/projects/build/filc-light" \
        "$USER_HOME/projects/build/filc-light-aarch64" \
        "$USER_HOME/projects/build/fil-c-light" \
        "$USER_HOME/projects/build/fil-c-light-aarch64" \
        "$USER_HOME/projects/fil-c-light/3rd-party/fil-c-llvm" \
        "$USER_HOME/projects/fil-c-light/.git/modules/3rd-party/fil-c-llvm"
}

# Tells whether the git checkout <dir> holds work its remote lacks: changes
# not committed, or commits on no remote branch.
unpushed_work() {   # $1 = dir
    [ -e "$1/.git" ] || return 1
    [ -n "$(as_user git -C "$1" status --porcelain 2>/dev/null)" ] && return 0
    [ -n "$(as_user git -C "$1" log --branches --not --remotes --oneline 2>/dev/null)" ]
}

# Removes the Fil-C-Light paths (see `filc_paths`). The emptied checkout
# folder is made again, as git expects a submodule folder there.
run_fil_c() {
    local path
    while IFS= read -r path; do
        if [ ! -e "$path" ] && [ ! -L "$path" ]; then
            continue
        fi
        if unpushed_work "$path"; then
            echo "fil-c: kept $path, which holds work not on its remote"
            continue
        fi
        rm -rf -- "$path"
        echo "fil-c: removed $path"
        case "$path" in
            */3rd-party/fil-c-llvm) as_user mkdir -p "$path" ;;
        esac
    done < <(filc_paths)
}

run_vpn() {
    local script="$USER_HOME/projects/vpnbackend/xray/clear-cache.sh"
    if [ ! -x "$script" ]; then
        echo "vpn: no $script"
        return 0
    fi
    as_user "$script"
}

run_php() {
    DEBIAN_FRONTEND=noninteractive apt-get purge -y 'php*'
    DEBIAN_FRONTEND=noninteractive apt-get autoremove -y
    echo "php: purged"
}

# Reports an unknown option and stops.
unknown_option() {   # $1 = option
    echo "free-disk.sh: unknown option '$1' (see --help)" >&2
    exit 2
}

main() {
    local arg action sudo=1 password="" have_password=""
    local -a args=()
    declare -A want=()
    for action in $ACTIONS; do
        want[$action]=1
    done
    want[rust]=0
    want[php]=0
    systemd-detect-virt --vm --quiet 2>/dev/null || want[firmware]=0
    for arg in "$@"; do
        if [ "$arg" = --only ]; then
            for action in $ACTIONS; do
                want[$action]=0
            done
        fi
    done
    for arg in "$@"; do
        case "$arg" in
            --only) args+=("$arg") ;;
            -h|--help) usage; exit 0 ;;
            --sudo) sudo=1 ;;
            --sudo=*) sudo=1; password="${arg#--sudo=}"; have_password=1; continue ;;
            --no-sudo) sudo="" ;;
            --filc) want[fil-c]=1 ;;
            --no-filc) want[fil-c]=0 ;;
            --no-*)
                action="${arg#--no-}"
                [ -n "${want[$action]+set}" ] || unknown_option "$arg"
                want[$action]=0 ;;
            --*)
                action="${arg#--}"
                [ -n "${want[$action]+set}" ] || unknown_option "$arg"
                want[$action]=1 ;;
            *) unknown_option "$arg" ;;
        esac
        case "$arg" in
            --only|--sudo|--no-sudo) ;;
            *) args+=("$arg") ;;
        esac
    done
    # Re-runs as root, without the password among the arguments; sudo asks for
    # it once, or takes the one --sudo=<password> gave.
    if [ "$(id -u)" != 0 ] && [ -n "$sudo" ]; then
        if [ -n "$have_password" ]; then
            exec sudo -S -p '' "$0" "${args[@]}" <<< "$password"
        fi
        exec sudo "$0" "${args[@]}"
    fi
    USER_NAME="${SUDO_USER:-$(id -un)}"
    USER_HOME="$(getent passwd "$USER_NAME" | cut -d: -f6)"
    local before
    before="$(free_space)"
    for action in $ACTIONS; do
        if [ "${want[$action]}" != 1 ]; then
            continue
        fi
        if [ "$(id -u)" != 0 ] && [[ " $ROOT_ACTIONS " == *" $action "* ]]; then
            echo "$action: skipped, as it needs root (--no-sudo)"
            continue
        fi
        "run_${action//-/_}"
    done
    echo "free space: $before -> $(free_space)"
}

main "$@"
