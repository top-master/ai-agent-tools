#!/usr/bin/env bash
# free-memory.sh -- frees RAM and swap by stopping background services, killing
# leftover PHP dev servers, moving /tmp off RAM, and deleting unused entries
# under /tmp.
#
# While /tmp is a tmpfs, every file in it sits in RAM or swap; deleting what no
# process uses gives that memory back. Masking systemd's tmp.mount keeps /tmp
# on the root disk from the next boot on.
#
# Usage:
#   free-memory.sh                    stop the services, kill every `php -S`
#                                     server, mask tmp.mount, then ask before
#                                     deleting each unused /tmp entry (needs
#                                     root; re-runs itself through sudo).
#   free-memory.sh --headless         the same, but delete every unused /tmp
#                                     entry without asking.
#   free-memory.sh --claude           also exit Claude Code last: kill every
#                                     `claude` process of the calling user
#                                     (detach long jobs first; see
#                                     free-RAM.md).
#   free-memory.sh --keep-laravel     leave PHP, MariaDB and MySQL alone (their
#                                     units, processes and `php -S` servers).
#   free-memory.sh --keep=<pid>       never kill or stop this process (nor its
#                                     children, nor the unit it is the main
#                                     process of); may be given more than once.
#   free-memory.sh --help             print this usage.
#
# Options combine, in any order.
#
# A /tmp entry counts as unused when no process has it (or anything inside it)
# as its working folder, an open file, or a mapped file, it holds no socket,
# nothing inside it changed in the last RECENT_MINUTES minutes, and it is not
# named after a live Claude Code session. A folder that is in use or recently
# changed only because of something deeper is searched one level down, hence a
# stale session folder next to a live one can still go.

set -uo pipefail

# Systemd units to stop, in this order: the docker socket first, else it
# starts `dockerd` again on the next docker call, and `containerd` after
# `dockerd`, which runs on top of it.
SERVICE_UNITS="docker.socket docker.service containerd.service
mariadb.socket mariadb.service apache2.service"

# Process names killed when they outlive their stopped unit (or were started
# by hand without one).
SERVICE_PROCESSES="dockerd containerd mariadbd apache2"

# Entries changed this recently are left alone; a build or test may be
# writing them between two open calls.
RECENT_MINUTES=10

# How many folder levels below /tmp the sweep descends into a folder that is
# in use only because of something deeper.
MAX_SWEEP_DEPTH=3

# `/tmp` entries never deleted: per-service private /tmp folders (a stopped
# service may still come back to them) and X server lock files.
KEEP_PATTERN='^(systemd-private-.*|snap-private-tmp|\.X[0-9]+-lock)$'

# Every /tmp path some process uses, one per line; set by `collect_in_use`.
IN_USE=""

# The ids of the Claude Code sessions a live `claude` process runs, one per
# line; set by `collect_live_sessions`. A folder named after one of them (Claude
# Code's scratch and task folders under /tmp/claude-<uid>/) is never deleted,
# no matter how long it sat unchanged.
LIVE_SESSIONS=""

# Set to 1 by --headless; deletes /tmp entries without asking.
HEADLESS=0

# Set to 1 once the user answers "a" (all); deletes the rest without asking.
DELETE_ALL=0

# Set to 1 by --claude; kills the calling user's Claude Code processes last.
KILL_CLAUDE=0

# Set to 1 by --keep-laravel; spares PHP, MariaDB and MySQL.
KEEP_LARAVEL=0

# Units and process names --keep-laravel spares.
LARAVEL_PATTERN='mariadb|mysql|php'

# Process ids given by --keep=<pid>, space-separated.
KEEP_PIDS=""

# MARK: Helpers.

# Prints the usage block at the top of this file.
print_usage() {
    sed -n '2,/^$/{s/^# \{0,1\}//;p}' "$0"
}

# Prints the available memory line of `free`, labeled with the given word.
print_available() {
    free -h | awk -v label="$1" '$1 == "Mem:" { print label " available RAM: " $7 }'
}

# Prints the total size of a path in a human-readable form.
size_of() {
    du -sh "$1" 2>/dev/null | cut -f1
}

# MARK: Kept processes.

# Succeeds when the process is one --keep named, or a descendant of one.
is_kept() {
    local pid=$1
    local kept
    [ -n "$KEEP_PIDS" ] || return 1
    while [ -n "$pid" ] && [ "$pid" -gt 1 ]; do
        for kept in $KEEP_PIDS; do
            [ "$pid" -eq "$kept" ] && return 0
        done
        # The parent id is the 4th field of /proc/<pid>/stat; the 2nd (the
        # name, in parentheses) may hold spaces, hence everything up to its
        # closing parenthesis goes first.
        pid=$(sed 's/^.*) [A-Za-z] \([0-9]*\).*/\1/' "/proc/$pid/stat" 2>/dev/null)
    done
    return 1
}

# Succeeds when --keep-laravel spares this unit or process name.
is_laravel() {
    [ "$KEEP_LARAVEL" -eq 1 ] && [[ $1 =~ $LARAVEL_PATTERN ]]
}

# Prints the given pids (one per line) that are not kept.
without_kept() {
    local pid
    while read -r pid; do
        [ -n "$pid" ] && ! is_kept "$pid" && echo "$pid"
    done
}

# Sends the given signal to the given newline-separated pids; prints how many.
signal_pids() {
    local signal=$1
    local pids=$2
    [ -n "$pids" ] || { echo 0; return; }
    # Splits the newline-separated pid list into separate arguments.
    # shellcheck disable=SC2086
    kill "-$signal" $pids 2>/dev/null
    echo "$pids" | wc -l
}

# MARK: Services.

# Stops every unit in `SERVICE_UNITS`, then kills any listed process that is
# still running; skips what --keep-laravel or --keep spares.
stop_services() {
    local unit
    local main_pid
    for unit in $SERVICE_UNITS; do
        if is_laravel "$unit" || ! systemctl is-active --quiet "$unit"; then
            continue
        fi
        main_pid=$(systemctl show -p MainPID --value "$unit" 2>/dev/null)
        if [ -n "$main_pid" ] && [ "$main_pid" != 0 ] && is_kept "$main_pid"; then
            echo "Keeping $unit (its main process $main_pid is kept)."
            continue
        fi
        echo "Stopping $unit ..."
        systemctl stop "$unit"
    done
    local name
    local pids
    for name in $SERVICE_PROCESSES; do
        is_laravel "$name" && continue
        pids=$(pgrep -x "$name" | without_kept)
        if [ -n "$pids" ]; then
            echo "Killing leftover $name processes ..."
            signal_pids TERM "$pids" >/dev/null
        fi
    done
}

# Kills every PHP built-in web server (`php -S <address> ...`), unless
# --keep-laravel spares PHP.
kill_php_servers() {
    local pids
    [ "$KEEP_LARAVEL" -eq 1 ] && return
    pids=$(pgrep -f '(^|/)php[0-9.]* -S ' | without_kept)
    if [ -z "$pids" ]; then
        return
    fi
    echo "Killing $(signal_pids TERM "$pids") php -S servers ..."
}

# MARK: Temp on disk.

# Masks systemd's tmp.mount, which mounts a tmpfs on /tmp, hence /tmp stays a
# folder of the root disk from the next boot on. A tmpfs mounted now stays
# until then, since unmounting it would take /tmp from the running programs.
# Does nothing once the unit is masked, or where no such unit exists.
keep_tmp_on_disk() {
    if [ "$(systemctl is-enabled tmp.mount 2>/dev/null)" = masked ]; then
        return
    fi
    if ! systemctl cat tmp.mount >/dev/null 2>&1; then
        return
    fi
    if systemctl mask tmp.mount >/dev/null 2>&1; then
        echo "Masked tmp.mount: /tmp is on the root disk from the next boot on."
    else
        echo "free-memory.sh: could not mask tmp.mount" >&2
    fi
}

# MARK: Claude.

# Kills the calling user's Claude Code processes: SIGTERM first, then SIGKILL
# for any still running after a few seconds. Runs last, since it may end the
# session that started this script.
kill_claude() {
    local user=${SUDO_USER:-$(id -un)}
    local pids
    pids=$(pgrep -x -u "$user" claude | without_kept)
    if [ -z "$pids" ]; then
        echo "No claude process of $user to kill."
        return
    fi
    echo "Killing $(signal_pids TERM "$pids") claude processes of $user ..."
    sleep 5
    pids=$(pgrep -x -u "$user" claude | without_kept)
    if [ -n "$pids" ]; then
        echo "Force-killing $(signal_pids KILL "$pids") claude processes ..."
    fi
}

# MARK: Temp sweep.

# Fills `IN_USE` with every /tmp path held as a working folder, open file, or
# mapped file by any process.
collect_in_use() {
    IN_USE=$(
        {
            find /proc/[0-9]*/cwd /proc/[0-9]*/fd -maxdepth 1 -type l \
                -printf '%l\n' 2>/dev/null
            awk '$6 ~ /^\/tmp\// { print $6 }' /proc/[0-9]*/maps 2>/dev/null
        } \
            | sed 's/ (deleted)$//' \
            | awk '$0 ~ /^\/tmp\// && !seen[$0]++'
    )
}

# Fills `LIVE_SESSIONS` with the session id of every live `claude` process: the
# one its record in ~/.claude/sessions/<pid>.json names, and the one a
# `--resume <id>` on its command line names.
collect_live_sessions() {
    local record
    local pid
    LIVE_SESSIONS=$(
        for record in /home/*/.claude/sessions/*.json /root/.claude/sessions/*.json; do
            [ -f "$record" ] || continue
            pid=${record##*/}
            pid=${pid%.json}
            kill -0 "$pid" 2>/dev/null || continue
            # The record ends without a newline; hence each id gets its own.
            sed -n 's/.*"sessionId":"\([^"]*\)".*/\1/p' "$record"
            echo
        done
        for pid in $(pgrep -x claude); do
            tr '\0' '\n' < "/proc/$pid/cmdline" 2>/dev/null | sed -n '/^--resume$/{n;p}'
        done
    )
}

# Succeeds when the entry's name is the id of a live Claude Code session.
is_live_session() {
    [ -n "$LIVE_SESSIONS" ] && printf '%s\n' "$LIVE_SESSIONS" | grep -qxF -- "${1##*/}"
}

# Succeeds when a process holds the path itself or anything inside it.
is_in_use() {
    printf '%s\n' "$IN_USE" \
        | awk -v path="$1" '
            $0 == path || index($0, path "/") == 1 { found = 1; exit }
            END { exit !found }'
}

# Succeeds when a process holds exactly this path.
is_held() {
    printf '%s\n' "$IN_USE" | grep -qxF -- "$1"
}

# Succeeds when the path holds a socket or something changed in it within
# `RECENT_MINUTES`.
is_busy() {
    [ -n "$(find "$1" \( -type s -o -mmin "-$RECENT_MINUTES" \) -print -quit 2>/dev/null)" ]
}

# Asks whether to delete the given path; succeeds on yes. Answers: y (yes),
# n (no, the default), a (yes to this and every later entry), q (quit).
confirm_delete() {
    if [ "$HEADLESS" -eq 1 ] || [ "$DELETE_ALL" -eq 1 ]; then
        return 0
    fi
    local answer
    printf 'Delete %s (%s)? [y/N/a/q]: ' "$1" "$2"
    # Reads from the terminal, hence piped input never answers; without a
    # terminal the entry is kept.
    if ! { read -r answer </dev/tty; } 2>/dev/null; then
        echo
        return 1
    fi
    case "$answer" in
        [yY]|[yY][eE][sS]) return 0 ;;
        [aA]) DELETE_ALL=1; return 0 ;;
        [qQ]) exit 0 ;;
    esac
    return 1
}

# Deletes one unused entry after `confirm_delete` agrees.
delete_entry() {
    local size
    size=$(size_of "$1")
    if ! confirm_delete "$1" "$size"; then
        return
    fi
    if rm -rf -- "$1"; then
        echo "Deleted $1 ($size)."
    else
        echo "free-memory.sh: could not fully delete $1" >&2
    fi
}

# Walks the entries of a folder: deletes each unused one, and descends into a
# folder that is in use or recently changed only because of something deeper.
sweep_folder() {
    local folder=$1
    local depth=$2
    local entry
    local name
    for entry in "$folder"/* "$folder"/.[!.]* "$folder"/..?*; do
        if [ ! -e "$entry" ] && [ ! -L "$entry" ]; then
            continue
        fi
        name=${entry##*/}
        if [ "$depth" -eq 1 ] && [[ $name =~ $KEEP_PATTERN ]]; then
            continue
        fi
        if is_live_session "$entry"; then
            continue
        fi
        if ! is_in_use "$entry" && ! is_busy "$entry"; then
            delete_entry "$entry"
            continue
        fi
        if [ -d "$entry" ] && [ ! -L "$entry" ] \
            && ! is_held "$entry" \
            && [ "$depth" -lt "$MAX_SWEEP_DEPTH" ]
        then
            sweep_folder "$entry" $((depth + 1))
        fi
    done
}

android_image_referenced() {
    local image=$1 relative=$2 avd_dir=$3 user_dir=$4 ini avd_path config
    for ini in "$avd_dir"/*.ini; do
        [ -f "$ini" ] || continue
        avd_path=$(sed -n 's/^path=//p' "$ini" | tr -d '\r' | head -1)
        if [ -z "$avd_path" ]; then
            avd_path=$(sed -n 's/^path.rel=//p' "$ini" | tr -d '\r' | head -1)
            [ -z "$avd_path" ] || avd_path="${ANDROID_USER_HOME:-$user_dir/.android}/$avd_path"
        fi
        config="$avd_path/config.ini"
        if [ -z "$avd_path" ] || [ ! -r "$config" ]; then
            echo "free-memory.sh: cannot read the registered AVD in $ini; keeping Android images" >&2
            return 0
        fi
        if grep -Fqx -e "image.sysdir.1=$relative/" -e "image.sysdir.1=$relative" \
            -e "image.sysdir.1=$image/" -e "image.sysdir.1=$image" "$config"; then
            return 0
        fi
    done
    return 1
}

sweep_unused_android_images() {
    local owner user_dir sdk avd_dir image relative package
    owner=${SUDO_USER:-$(id -un)}
    user_dir=$(getent passwd "$owner" | cut -d: -f6)
    sdk=${ANDROID_SDK_ROOT:-${ANDROID_HOME:-"$user_dir/Android/Sdk"}}
    avd_dir=${ANDROID_AVD_HOME:-"${ANDROID_USER_HOME:-$user_dir/.android}/avd"}
    [ -x "$sdk/cmdline-tools/latest/bin/sdkmanager" ] || return 0
    command -v fuser >/dev/null || return 0
    for image in "$sdk"/system-images/*/*/*; do
        [ -f "$image/source.properties" ] || continue
        relative=${image#"$sdk"/}
        if android_image_referenced "$image" "$relative" "$avd_dir" "$user_dir"; then
            continue
        fi
        if fuser -s "$image"/*.img "$image"/kernel-* 2>/dev/null || is_busy "$image"; then
            continue
        fi
        package=${relative//\//;}
        if confirm_delete "$image" "$(size_of "$image")"; then
            runuser -u "$owner" -- "$sdk/cmdline-tools/latest/bin/sdkmanager" --uninstall "$package" \
                || echo "free-memory.sh: could not uninstall $package" >&2
        fi
    done
}

# MARK: Main.

for arg in "$@"; do
    case "$arg" in
        --headless) HEADLESS=1 ;;
        --claude) KILL_CLAUDE=1 ;;
        --keep-laravel) KEEP_LARAVEL=1 ;;
        --keep=*)
            if ! [[ ${arg#--keep=} =~ ^[0-9]+$ ]]; then
                echo "free-memory.sh: --keep needs a process id: $arg" >&2
                exit 1
            fi
            KEEP_PIDS="$KEEP_PIDS ${arg#--keep=}"
            ;;
        -h|--help) print_usage; exit 0 ;;
        *)
            echo "free-memory.sh: unknown option: $arg" >&2
            print_usage >&2
            exit 1
            ;;
    esac
done

if [ "$(id -u)" -ne 0 ]; then
    exec sudo "$0" "$@"
fi

print_available "Before:"
stop_services
kill_php_servers
keep_tmp_on_disk
collect_in_use
collect_live_sessions
sweep_folder /tmp 1
sweep_unused_android_images
if [ "$KILL_CLAUDE" -eq 1 ]; then
    kill_claude
fi
print_available "After:"
