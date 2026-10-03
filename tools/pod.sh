# pod.sh -- installs and removes a script's dependencies through one shared
# list, sourced (not executed) by a script under `~/AGENT-tools/tools/`, for
# example `pdf.sh`.
#
# The caller lists its dependencies once, and --install and --uninstall both
# walk that same list:
#
#   . "$(dirname "$(readlink -f "$0")")/pod.sh"
#
#   declare_dependencies() {
#       pod <step>          # runs dependency_<step> "$1", or the package
#       pod <package>       # <package> itself when no such function exists
#       sub_pod <package>   # a package the pods pull in
#   }
#
#   case "$1" in
#       --install) manage_dependencies install ;;
#       --uninstall) manage_dependencies uninstall ;;
#   esac
#
# `pod` installs its packages, and on --uninstall removes the ones --install
# added. `sub_pod` names a package the pods pull in; --install relies on the
# pods to bring it in, and --uninstall removes it only once no installed
# package still needs it.
#
# The caller defines:
#   - `declare_dependencies`: the `pod` and `sub_pod` calls, in order;
#   - `dependency_<step>` for each named step: takes the mode (`install` or
#     `uninstall`), usually calling `manage_packages "$1" <package>...`;
#   - `check_tools`: reports, after --install, whether everything is ready.
#
# `$STATE_FILE` (where --install records the packages it added) defaults to
# `/var/lib/<script>-sh/installed-packages`; set it before sourcing to move
# it. The shared steps `pod package_index` (refresh the package index) and
# `pod font_cache` (refresh the font cache), and `require_command`, come
# with this file.
#
# Both modes need root; `manage_dependencies` re-runs the caller through
# sudo with the same option.

# MARK: State.

# Names the sourcing script in every message, for example `pdf.sh`.
POD_SCRIPT=$(basename "$0")

# Lists the packages --install itself added, one per line; --uninstall
# removes only these, hence a package that was there before stays. The
# caller may set its own path before sourcing this file.
STATE_FILE=${STATE_FILE:-/var/lib/$(basename "$0" .sh)-sh/installed-packages}

# Picks which calls in `declare_dependencies` do work, set by `pod_process`:
#   - `root`: only `pod` calls (--install);
#   - `all`: `pod` and `sub_pod` calls (the first --uninstall pass);
#   - `subs`: only `sub_pod` calls (each later --uninstall pass).
# A call outside the picked kind returns at once.
POD_MODE=all

# Tells the `dependency_<name>` functions which mode runs (`install` or
# `uninstall`); set by `manage_dependencies`.
DEPENDENCY_MODE=""

# Tells `pod` and `manage_packages` who called: `pod` for a call from
# `declare_dependencies`, `sub_pod` while `sub_pod` hands its package over.
DEPENDENCY_KIND=pod

# Counts the dependencies still pending after each `pod` and `sub_pod`
# call: on --install the packages still missing, on --uninstall the ones
# still installed. `pod_process` repeats the --uninstall passes until it
# reaches zero or stops changing.
PENDING_COUNT=0

# Names every `sub_pod` package seen so far, one per line; a recommendation
# from one of these does not keep another sub-pod installed.
SUB_POD_PACKAGES=""

# Explains, one line each, why the last --uninstall pass kept a sub-pod.
SUB_POD_REPORT=""

# Names, one per line, the installed sub-pods that only other members of
# this set still need (a dependency loop such as two packages that depend
# on each other); set by `find_sub_pod_loops` once the passes stall.
SUB_POD_LOOPS=""

# Names every package installed before the current run started, one per
# line; set by `manage_dependencies`. A package missing here was added by
# this run, even when an earlier step pulled it in as a dependency.
PREINSTALLED_PACKAGES=""

# MARK: Dependency setup.

# Runs every step `declare_dependencies` lists in the given mode (`install`
# or `uninstall`), re-running through sudo when not root.
manage_dependencies() {
    local mode=$1
    if [ "$(id -u)" -ne 0 ]; then
        exec sudo "$0" "--$mode"
    fi
    mkdir -p "$(dirname "$STATE_FILE")"
    touch "$STATE_FILE"
    PREINSTALLED_PACKAGES=$(
        dpkg-query -W -f='${db:Status-Abbrev} ${Package}\n' \
            | awk '$1 == "ii" { print $2 }'
    )
    DEPENDENCY_MODE=$mode
    pod_process
    if [ "$mode" = install ]; then
        check_tools
    fi
}

# Walks `declare_dependencies` for the current `DEPENDENCY_MODE`.
#
# --install runs only the pods, since the sub-pods come in with them.
# --uninstall runs one pass over everything, then repeats the sub-pod passes
# while each one still frees packages: a sub-pod that another sub-pod needs
# becomes free once that one is gone. When a pass frees nothing, sub-pods
# that only need each other are freed together, then the passes go on.
pod_process() {
    PENDING_COUNT=0
    if [ "$DEPENDENCY_MODE" = install ]; then
        POD_MODE=root
        declare_dependencies
        if [ "$PENDING_COUNT" -gt 0 ]; then
            echo "$POD_SCRIPT: $PENDING_COUNT packages are still missing" >&2
        fi
        return
    fi

    POD_MODE=all
    declare_dependencies
    POD_MODE=subs
    local previous_count=-1
    while true; do
        PENDING_COUNT=0
        SUB_POD_REPORT=""
        declare_dependencies
        if [ "$PENDING_COUNT" -eq 0 ]; then
            break
        fi
        if [ "$PENDING_COUNT" -eq "$previous_count" ] \
            && ! find_sub_pod_loops
        then
            break
        fi
        previous_count=$PENDING_COUNT
    done
    printf '%s' "$SUB_POD_REPORT"
}

# Sets `SUB_POD_LOOPS` to the installed sub-pods that nothing outside that
# set needs, and fails when that set is empty or the same as before.
#
# It starts from every installed sub-pod and keeps dropping each one that a
# package outside the set still needs, until no more drops happen.
find_sub_pod_loops() {
    local candidates=""
    local package
    while read -r package; do
        if [ -n "$package" ] && is_installed "$package"; then
            candidates+="$package"$'\n'
        fi
    done <<< "$SUB_POD_PACKAGES"

    local changed=1
    while [ "$changed" -eq 1 ]; do
        changed=0
        local kept=""
        while read -r package; do
            if [ -z "$package" ]; then
                continue
            fi
            if is_needed_outside "$package" "$candidates"; then
                changed=1
            else
                kept+="$package"$'\n'
            fi
        done <<< "$candidates"
        candidates=$kept
    done

    if [ -z "$candidates" ] || [ "$candidates" = "$SUB_POD_LOOPS" ]; then
        return 1
    fi
    SUB_POD_LOOPS=$candidates
}

# Tells whether a package outside the given set (one name per line) depends
# on the package, or a package that is no sub-pod recommends it, or someone
# installed it by hand before `$POD_SCRIPT`.
is_needed_outside() {
    local package=$1
    local members=$2
    local user
    for user in $(list_package_users "$package" --no-recommends); do
        if ! grep -qxF "$user" <<< "$members"; then
            return 0
        fi
    done
    for user in $(list_package_users "$package" --no-depends --no-pre-depends); do
        if ! grep -qxF "$user" <<< "$SUB_POD_PACKAGES"; then
            return 0
        fi
    done
    is_hand_installed "$package"
}

# Runs one dependency step: `dependency_<name>` when it exists, else the
# package `<name>` itself.
pod() {
    if [ "$POD_MODE" = subs ] && [ "$DEPENDENCY_KIND" = pod ]; then
        return
    fi
    if declare -F "dependency_$1" >/dev/null; then
        "dependency_$1" "$DEPENDENCY_MODE"
    else
        manage_packages "$DEPENDENCY_MODE" "$1"
    fi
}

# Hands a package to `pod` once it needs work: on --install while it is
# missing, on --uninstall once no installed package still needs it.
sub_pod() {
    if [ "$POD_MODE" = root ]; then
        return
    fi
    local package=$1
    if ! grep -qxF "$package" <<< "$SUB_POD_PACKAGES"; then
        SUB_POD_PACKAGES+="$package"$'\n'
    fi

    if [ "$DEPENDENCY_MODE" = install ]; then
        if ! is_installed "$package"; then
            DEPENDENCY_KIND=sub_pod pod "$package"
        fi
        return
    fi
    if ! is_installed "$package"; then
        return
    fi
    local reason
    reason=$(describe_sub_pod_need "$package")
    if [ -n "$reason" ]; then
        SUB_POD_REPORT+="$POD_SCRIPT: keeping $package; $reason"$'\n'
        PENDING_COUNT=$((PENDING_COUNT + 1))
        return
    fi
    DEPENDENCY_KIND=sub_pod pod "$package"
}

# Prints why a sub-pod package is still needed, or nothing when it is free:
#   - an installed package depends on it;
#   - an installed package that is not a sub-pod recommends it;
#   - someone installed it by hand before `$POD_SCRIPT`.
describe_sub_pod_need() {
    local package=$1
    local hard_users
    hard_users=$(
        list_package_users "$package" --no-recommends \
            | tr ' ' '\n' \
            | filter_out_loop_members "$package" \
            | tr '\n' ' ' \
            | sed 's/ $//'
    )
    if [ -n "$hard_users" ]; then
        echo "needed by $hard_users"
        return
    fi
    local recommending_users
    recommending_users=$(
        list_package_users "$package" --no-depends --no-pre-depends \
            | tr ' ' '\n' \
            | grep -vxF -f <(printf '%s' "$SUB_POD_PACKAGES") \
            | tr '\n' ' '
    )
    if [ -n "$recommending_users" ]; then
        echo "recommended by ${recommending_users% }"
        return
    fi
    if is_hand_installed "$package"; then
        echo "it was installed by hand before $POD_SCRIPT"
    fi
}

# Drops, from the user names on standard input, the members of
# `SUB_POD_LOOPS` when the given package is a member too; a loop member
# needed only by its own loop counts as free.
filter_out_loop_members() {
    if grep -qxF "$1" <<< "$SUB_POD_LOOPS"; then
        grep -vxF -f <(printf '%s' "$SUB_POD_LOOPS")
    else
        cat
    fi
}

# Tells whether someone installed the package by hand before `$POD_SCRIPT`: apt
# marks it manual and `STATE_FILE` does not list it.
is_hand_installed() {
    ! grep -qxF "$1" "$STATE_FILE" \
        && apt-mark showmanual "$1" | grep -qxF "$1"
}

# Prints, space-separated, the installed packages that use the given one,
# narrowed by extra `apt-cache rdepends` flags; conflicts, breaks, replaces,
# suggestions, and enhancements never count as use.
list_package_users() {
    local package=$1
    shift
    apt-cache rdepends --installed --no-suggests --no-enhances \
        --no-conflicts --no-breaks --no-replaces "$@" "$package" \
        | tail -n +3 \
        | sed 's/^[ |]*//' \
        | grep -vxF "$package" \
        | sort -u \
        | tr '\n' ' ' \
        | sed 's/ $//'
}

# MARK: Shared steps.

# Refreshes the package index before installing; removal needs no index.
dependency_package_index() {
    if [ "$1" = install ]; then
        apt-get update
    fi
}

# Rebuilds the font cache, hence added fonts show up and removed ones drop
# out, in both modes; skipped once a removal took fontconfig itself.
dependency_font_cache() {
    if command -v fc-cache >/dev/null 2>&1; then
        fc-cache -f >/dev/null
    fi
}

# Fails with a hint to run --install when a command is missing.
require_command() {
    if ! command -v "$1" >/dev/null 2>&1; then
        echo "$POD_SCRIPT: '$1' is missing; run: $POD_SCRIPT --install" >&2
        exit 1
    fi
}

# MARK: Package handling.

# Installs or removes the given packages, as the mode says, then counts
# each one still pending in `PENDING_COUNT`. A package `sub_pod` hands over
# is already known to be free, hence it skips the pod checks and only has to
# pass `remove_sub_pod_package`'s guard.
manage_packages() {
    local mode=$1
    shift
    local package
    for package in "$@"; do
        if [ "$mode" = install ]; then
            install_package "$package"
            if ! is_installed "$package"; then
                PENDING_COUNT=$((PENDING_COUNT + 1))
            fi
            continue
        fi
        if [ "$DEPENDENCY_KIND" = sub_pod ]; then
            remove_sub_pod_package "$package"
        else
            uninstall_package "$package"
        fi
        if is_installed "$package"; then
            PENDING_COUNT=$((PENDING_COUNT + 1))
        fi
    done
}

# Installs a package that is missing and records it in `STATE_FILE`; a
# package that was installed before this run is left alone and not recorded.
install_package() {
    local package=$1
    if grep -qxF "$package" <<< "$PREINSTALLED_PACKAGES"; then
        echo "$POD_SCRIPT: $package is already installed"
        return
    fi
    if is_installed "$package"; then
        echo "$POD_SCRIPT: $package came in with an earlier step"
        remember_package "$package"
        return
    fi
    if DEBIAN_FRONTEND=noninteractive apt-get install -y "$package"; then
        remember_package "$package"
    else
        echo "$POD_SCRIPT: installing $package failed" >&2
    fi
}

# Adds a package to `STATE_FILE` once.
remember_package() {
    if ! grep -qxF "$1" "$STATE_FILE"; then
        echo "$1" >> "$STATE_FILE"
    fi
}

# Removes a package --install added, unless removing it would also remove
# a package that --install did not add.
uninstall_package() {
    local package=$1
    if ! grep -qxF "$package" "$STATE_FILE"; then
        if is_installed "$package"; then
            echo "$POD_SCRIPT: keeping $package; it was installed before $POD_SCRIPT"
        fi
        return
    fi
    if ! is_installed "$package"; then
        forget_package "$package"
        return
    fi

    # Asks apt what the removal would take along, without removing anything.
    local removal_plan
    removal_plan=$(apt-get -s remove "$package" | awk '/^Remv / { print $2 }')
    local removed
    local blockers=()
    for removed in $removal_plan; do
        if [ "$removed" != "$package" ] && ! grep -qxF "$removed" "$STATE_FILE"; then
            blockers+=("$removed")
        fi
    done
    if [ "${#blockers[@]}" -gt 0 ]; then
        echo "$POD_SCRIPT: keeping $package; ${blockers[*]} still needs it"
        return
    fi
    remove_package "$package"
}

# Removes a sub-pod package unless apt would take along a package that is
# no sub-pod; removing a loop member takes the rest of its loop along.
remove_sub_pod_package() {
    local package=$1
    local removed
    for removed in $(apt-get -s remove "$package" | awk '/^Remv / { print $2 }'); do
        if ! grep -qxF "$removed" <<< "$SUB_POD_PACKAGES"; then
            echo "$POD_SCRIPT: keeping $package; removing it would take $removed"
            return
        fi
    done
    remove_package "$package"
}

# Removes a package and drops it from `STATE_FILE`.
remove_package() {
    local package=$1
    if DEBIAN_FRONTEND=noninteractive apt-get remove -y "$package"; then
        forget_package "$package"
    else
        echo "$POD_SCRIPT: removing $package failed" >&2
    fi
}

# Tells whether dpkg has the package fully installed.
is_installed() {
    dpkg-query -W -f='${Status}' "$1" 2>/dev/null | grep -q '^install ok installed$'
}

# Drops a package from `STATE_FILE`.
forget_package() {
    local remaining
    remaining=$(grep -vxF "$1" "$STATE_FILE")
    if [ -n "$remaining" ]; then
        printf '%s\n' "$remaining" > "$STATE_FILE"
    else
        : > "$STATE_FILE"
    fi
}
