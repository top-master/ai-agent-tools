#!/usr/bin/env bash
# update-claude.sh -- update a chosen user's Claude Code native install.
#
# Fixes the common "claude update silently fails" case: when a user's ~/.local
# is root-owned, the updater cannot create ~/.local/state or write the new
# version into ~/.local/share/claude/versions and fails with EACCES. This
# reclaims ownership of the user's ~/.local subtree, then runs the update as
# that user.
#
# Assumes it is run as root (via `sudo update-claude.sh`) -- it chowns another
# user's home subtree and runs the update on their behalf, so no password is
# handled here; the caller's sudo already granted root.

set -uo pipefail

if [ "$(id -u)" -ne 0 ]; then
    echo "This script must run as root. Re-run it with: sudo $0" >&2
    exit 1
fi

# --- pick the target user -------------------------------------------------
# Enumerate real accounts from the passwd db -- normal login users
# (UID 1000..59999) plus root. Never assume a specific account name exists.
mapfile -t USERS < <(getent passwd | awk -F: '($3>=1000 && $3<60000) || $3==0 {print $1}')
if [ "${#USERS[@]}" -eq 0 ]; then
    echo "No candidate users found in the passwd database." >&2
    exit 1
fi

echo "Which user's Claude Code should be updated?"
for idx in "${!USERS[@]}"; do
    u="${USERS[$idx]}"
    home=$(getent passwd "$u" | cut -d: -f6)
    if [ -x "$home/.local/bin/claude" ] || [ -d "$home/.local/share/claude" ]; then
        marker="(claude installed)"
    else
        marker="(no claude install found)"
    fi
    printf "  %2d) %-20s %s\n" "$((idx+1))" "$u" "$marker"
done

printf "Enter a number [1-%d]: " "${#USERS[@]}"
read -r choice
if ! [[ "$choice" =~ ^[0-9]+$ ]] || [ "$choice" -lt 1 ] || [ "$choice" -gt "${#USERS[@]}" ]; then
    echo "Invalid selection." >&2
    exit 1
fi
TARGET="${USERS[$((choice-1))]}"
THOME=$(getent passwd "$TARGET" | cut -d: -f6)
TGROUP=$(id -gn "$TARGET")

if [ -z "$THOME" ] || [ ! -d "$THOME" ]; then
    echo "User '$TARGET' has no valid home directory (${THOME:-none})." >&2
    exit 1
fi

# --- show current version -------------------------------------------------
CLAUDE="$THOME/.local/bin/claude"
if [ ! -x "$CLAUDE" ]; then
    echo "Claude Code is not installed for $TARGET (no $CLAUDE)."
    echo "This script updates an existing install; install Claude Code first."
    exit 1
fi
cur=$(runuser -u "$TARGET" -- "$CLAUDE" --version 2>/dev/null | awk '{print $1; exit}')
echo "Current Claude Code version for $TARGET: ${cur:-unknown}"

# --- confirm --------------------------------------------------------------
printf "Update Claude Code for %s now? [y/N]: " "$TARGET"
read -r ans
case "$ans" in
    [yY]|[yY][eE][sS]) ;;
    *) echo "Aborted."; exit 0 ;;
esac

# --- reclaim ownership, then update --------------------------------------
# The updater writes under ~/.local (versions/ and state/); any root-owned
# part there makes it fail with EACCES. Reclaim the whole subtree for the
# user (a no-op when already correctly owned).
if [ -d "$THOME/.local" ]; then
    echo "Ensuring $THOME/.local is owned by $TARGET:$TGROUP ..."
    chown -R "$TARGET:$TGROUP" "$THOME/.local"
fi

echo "Running 'claude update' as $TARGET ..."
runuser -u "$TARGET" -- "$CLAUDE" update

# --- report ---------------------------------------------------------------
new=$(runuser -u "$TARGET" -- "$CLAUDE" --version 2>/dev/null | awk '{print $1; exit}')
echo "Done. Claude Code version for $TARGET is now: ${new:-unknown}"
echo "Note: a running 'claude' process keeps its old version until restarted."
