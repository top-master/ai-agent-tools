#!/bin/bash
# prepare.sh — grant chosen users access to the shared AGENT-tools folder.
#
# A trimmed cousin of dev.sh: it keeps that script's "share the rule
# folder" and "merge drifting copies" jobs and drops everything else —
# no --backup/--restore, no Claude credential handling, no dev shell.
# Its one Claude setting turns off the left-arrow gesture that leaves a
# session for the agents view. Otherwise, all it does is make
# ~/AGENT-tools reachable by the users you name and fold any private
# copy each of them keeps into the one shared folder. It also opens
# the plain shell scripts kept directly in root's home (load.sh and its
# siblings) to group read and execute, never write, and drops a symlink
# to each into every granted user's home, so that a member can find and
# launch ~/load.sh directly instead of through sudo (root's home itself
# stays unlistable).
#
# Access is carried by a shared group (agentshare): a member can
# traverse root's home far enough to reach the folder and has group
# read-write inside it. So "granting access" means adding the user to
# that group and making sure the folder's group, permission, and setgid
# bits are in place. Each granted user's own ~/AGENT-tools copy is then
# merged into the real folder and replaced by a symlink, so everyone
# edits one folder instead of drifting copies. Every change is checked
# first and made only when missing, so a rerun changes nothing that is
# already right.
#
# Must run as root — only root can change group membership and the bits
# on root's home. Run it with sudo.
#
# Usage:
#   prepare.sh                 list the machine's users and ask which
#                              ones to grant; reply with space-separated
#                              names, or a ^regex to match many at once.
#   prepare.sh <name>...       grant those users without asking.
#   prepare.sh '^<regex>'      grant every listed user the ERE matches
#                              (a leading ^ is what marks a reply as a
#                              pattern; quote it so the shell keeps it).

set -u

GROUP=agentshare

# The shared folder is this script's own grandparent
# (.../AGENT-tools/tools/prepare.sh -> .../AGENT-tools); the folder to
# punch a traverse hole through is that folder's parent (root's home).
SELF=$(readlink -f "$0")
AGENT_TOOLS=$(dirname "$(dirname "$SELF")")
PARENT=$(dirname "$AGENT_TOOLS")

# ── Windows (Git Bash / MSYS2) fast path ────────────────────────────
# None of the group, permission, merge, or symlink logic applies on
# Windows; all we need is to drop the AGENTS.md template into each
# agent's global config folder and (optionally) disable the left-arrow
# Claude gesture. Detect MSYS/MinGW by $OSTYPE or uname and handle
# everything here so the Linux-only remainder is never reached.
case "${OSTYPE:-}" in
  msys*|mingw*|cygwin*) _win=1 ;;
  *)
    case "$(uname -s 2>/dev/null)" in
      MINGW*|MSYS*|CYGWIN*) _win=1 ;;
      *) _win= ;;
    esac ;;
esac

if [ -n "${_win:-}" ]; then
  home=$HOME
  template=$AGENT_TOOLS/tools/template-AGENTS.md
  if [ ! -f "$template" ]; then
    echo "prepare.sh: template not found: $template" >&2
    exit 1
  fi

  mkdir -p "$home/.claude" "$home/.codex" "$home/.gemini/config"
  cp "$template" "$home/.claude/AGENTS.md"
  cp "$template" "$home/.codex/AGENTS.md"
  cp "$template" "$home/.gemini/config/AGENTS.md"
  echo "prepare.sh: installed AGENTS.md into ~/.claude, ~/.codex, and ~/.gemini/config"

  # Make ~/AGENT-tools point at the real folder (this script's
  # grandparent) via a directory junction, unless it already does.
  # Junctions work without admin, unlike symbolic links.
  _link=$home/AGENT-tools
  _target_resolved=$(readlink -f "$AGENT_TOOLS" 2>/dev/null || echo "$AGENT_TOOLS")
  if [ -e "$_link" ] || [ -L "$_link" ]; then
    _link_resolved=$(readlink -f "$_link" 2>/dev/null || echo "$_link")
    if [ "$_link_resolved" = "$_target_resolved" ]; then
      echo "prepare.sh: ~/AGENT-tools already points to $AGENT_TOOLS"
    else
      echo "prepare.sh: ~/AGENT-tools exists but does not point to $AGENT_TOOLS; leave it or merge by hand" >&2
    fi
  else
    cmd //c "mklink /J \"$(cygpath -w "$_link")\" \"$(cygpath -w "$AGENT_TOOLS")\"" >/dev/null \
      && echo "prepare.sh: linked ~/AGENT-tools -> $AGENT_TOOLS (junction)"
  fi

  # Disable the left-arrow agents gesture in Claude Code.  Pure
  # bash/sed/awk — no python or node required.
  _claude_json=$home/.claude.json
  if [ ! -f "$_claude_json" ]; then
    printf '{\n  "leftArrowOpensAgents": false\n}\n' > "$_claude_json"
    echo "prepare.sh: turned off the left-arrow agents view in $_claude_json"
  elif grep -q '"leftArrowOpensAgents"[[:space:]]*:[[:space:]]*false' "$_claude_json"; then
    :  # already disabled — nothing to do
  else
    _tmp=$_claude_json.prepare-tmp
    if grep -q '"leftArrowOpensAgents"' "$_claude_json"; then
      # Key present with a non-false value — flip it.
      sed 's/\("leftArrowOpensAgents"[[:space:]]*:\)[^,}]*/\1 false/' \
        "$_claude_json" > "$_tmp" && mv "$_tmp" "$_claude_json"
    else
      # Key absent — insert before the closing brace.
      awk '/^[[:space:]]*\}[[:space:]]*$/ && !done {
        print "  ,\"leftArrowOpensAgents\": false"; done=1
      } { print }' "$_claude_json" > "$_tmp" && mv "$_tmp" "$_claude_json"
    fi
    echo "prepare.sh: turned off the left-arrow agents view in $_claude_json"
  fi

  echo "prepare.sh: done (Windows)"
  exit 0
fi
# ── end Windows fast path ───────────────────────────────────────────

if [ "$(id -u)" -ne 0 ]; then
  echo "prepare.sh: must run as root (it changes group membership and permission bits); use sudo" >&2
  exit 1
fi

# The candidate users: root plus the normal login accounts (uid 1000+,
# below the nobody range). System daemon accounts are left out — they
# never edit the rule folder.
mapfile -t candidates < <(
  getent passwd | awk -F: '$3 == 0 || ($3 >= 1000 && $3 < 60000) { print $1 }'
)
if [ ${#candidates[@]} -eq 0 ]; then
  echo "prepare.sh: found no user accounts to offer" >&2
  exit 1
fi

# in_group: is $1 already a member of the shared group?
in_group() { id -nG "$1" 2>/dev/null | grep -qw "$GROUP"; }

# home_of: a user's home directory; fails (empty output, non-zero) when
# the user has none.
home_of() { getent passwd "$1" | cut -d: -f6 | grep .; }

# merge_user: fold one granted user's own ~/AGENT-tools copy into the
# single real folder, then leave a symlink in its place so that user's
# ~/AGENT-tools names the shared folder from then on. This is dev.sh's
# merge_agent_tools, one user at a time:
#   - a file the real folder lacks moves over;
#   - an identical file is dropped as a duplicate;
#   - a file that differs stays behind with a warning to merge by hand.
# The link is made by the user (not made by root and re-owned: this
# system's uutils chown follows the symlink even with -h and would
# re-own the real folder by mistake), and it is skipped while any
# un-merged file is still behind. The owner's own home holds the real
# folder itself, so that case is a no-op.
merge_user() {
  local user=$1 real=$AGENT_TOOLS home copy f rel
  home=$(home_of "$user") || return 0
  copy=$home/AGENT-tools

  # The real folder itself (root's copy) — nothing to merge or link.
  [ "$copy" = "$real" ] && return 0
  # Already a symlink: this user is merged; nothing to do.
  [ -L "$copy" ] && return 0

  if [ -d "$copy" ]; then
    while IFS= read -r -d '' f; do
      rel=${f#"$copy"/}
      if [ ! -e "$real/$rel" ]; then
        mkdir -p "$real/$(dirname "$rel")"
        mv "$f" "$real/$rel"
      elif cmp -s "$f" "$real/$rel"; then
        rm "$f"
      else
        echo "prepare.sh: $f differs from $real/$rel; merge it by hand" >&2
      fi
    done < <(find "$copy" -type f -print0)
    # Drop emptied sub-folders, and the copy itself once empty.
    find "$copy" -depth -type d -empty -delete
  fi

  # A leftover folder means a manual merge is still pending, so hold off
  # on the link until the next run rather than destroying data.
  if [ ! -e "$copy" ]; then
    su "$user" -c "ln -s '$real' '$copy'" \
      && echo "prepare.sh: linked $copy -> $real"
  fi
}

# link_home_scripts: make the shell scripts that live directly in root's
# home findable from a granted user's own home, so `~/load.sh` works
# without sudo. Group read+execute (set below) makes them runnable by
# their full /root path, but root's home stays unreadable, so a member
# cannot list or tab-complete them there; a per-script symlink in the
# user's own home gives each one a reachable name. For each *.sh in
# root's home:
#   - the owner's own home already holds the real scripts — a no-op;
#   - a missing name gets a fresh symlink to the canonical script;
#   - a symlink pointing elsewhere is repointed at the canonical script;
#   - a real file of that name is left untouched with a warning, so a
#     private script or an un-merged copy is never clobbered.
# The link is made by the user (their home, their ownership), the same
# reason merge_user makes its link that way.
link_home_scripts() {
  local user=$1 home sh base target
  home=$(home_of "$user") || return 0
  # Root's own home already holds the real scripts — nothing to link.
  [ "$home" = "$PARENT" ] && return 0
  while IFS= read -r -d '' sh; do
    base=${sh##*/}
    target=$home/$base
    if [ -L "$target" ]; then
      [ "$(readlink "$target")" = "$sh" ] && continue
      su "$user" -c "ln -sfn '$sh' '$target'" \
        && echo "prepare.sh: relinked $target -> $sh"
    elif [ -e "$target" ]; then
      echo "prepare.sh: $target exists and is not a link to $sh; leave it or merge by hand" >&2
    else
      su "$user" -c "ln -s '$sh' '$target'" \
        && echo "prepare.sh: linked $target -> $sh"
    fi
  done < <(find "$PARENT" -maxdepth 1 -type f -name '*.sh' -print0)
}

# disable_left_arrow_agents: turn off Claude Code's "left arrow opens
# agents" gesture for one granted user, so that a stray left-arrow press
# on an empty prompt never leaves the session.
#
# The gesture is the `leftArrowOpensAgents` key of the user's global
# config (`~/.claude.json`); it has no keybinding to move elsewhere, and
# `false` turns it off. The file is edited as the user, so that it keeps
# its owner; every other key stays as it was, and a key that is already
# `false` leaves the file untouched. A running Claude session may keep
# its old value until it restarts.
disable_left_arrow_agents() {
  local user=$1 home
  home=$(home_of "$user") || return 0
  su "$user" -c "python3 - '$home/.claude.json'" <<'PY'
import json
import os
import sys

path = sys.argv[1]
try:
    with open(path, encoding="utf-8") as file:
        config = json.load(file)
except FileNotFoundError:
    config = {}
except (OSError, ValueError) as error:
    print(f"prepare.sh: cannot read {path} ({error}); left it alone", file=sys.stderr)
    sys.exit(0)
if config.get("leftArrowOpensAgents") is False:
    sys.exit(0)
config["leftArrowOpensAgents"] = False
temporary = path + ".prepare-tmp"
with open(temporary, "w", encoding="utf-8") as file:
    json.dump(config, file, indent=2)
    file.write("\n")
os.replace(temporary, path)
print(f"prepare.sh: turned off the left-arrow agents view in {path}")
PY
}

# list_users: show the candidates, marking who is already in the group,
# so the operator can see who still needs granting.
list_users() {
  local u
  echo "prepare.sh: users on this machine (* = already in $GROUP):"
  for u in "${candidates[@]}"; do
    if in_group "$u"; then
      printf '  * %s\n' "$u"
    else
      printf '    %s\n' "$u"
    fi
  done
}

# resolve: turn a raw reply into the user names to grant. A reply that
# starts with ^ is an extended regular expression matched against the
# candidate names (the ^ stays part of the pattern, anchoring at the
# start as usual); anything else is a plain space-separated name list.
resolve() {
  local reply=$1
  # Trim surrounding whitespace so "  ^dev " still reads as a pattern.
  reply=${reply#"${reply%%[![:space:]]*}"}
  reply=${reply%"${reply##*[![:space:]]}"}
  [ -z "$reply" ] && return 0
  if [ "${reply:0:1}" = '^' ]; then
    printf '%s\n' "${candidates[@]}" | grep -E -- "$reply"
  else
    # Deliberately unquoted: split the reply on spaces into names.
    printf '%s\n' $reply
  fi
}

# Gather the reply: command-line arguments win; with none, list the
# users and ask. A pattern passed as an argument must be quoted so the
# shell does not expand it, e.g. prepare.sh '^dev'.
if [ $# -gt 0 ]; then
  reply="$*"
else
  if [ ! -t 0 ]; then
    echo "prepare.sh: no users given and no terminal to ask on; pass names or a ^pattern" >&2
    exit 1
  fi
  list_users
  read -r -p "grant which users? (space-separated names, or ^regex): " reply \
    || { echo; echo "prepare.sh: no answer; nothing granted" >&2; exit 1; }
fi

# Turn the reply into a de-duplicated set of real users.
mapfile -t chosen < <(resolve "$reply" | sort -u)
users=()
if [ ${#chosen[@]} -gt 0 ]; then
  for u in "${chosen[@]}"; do
    [ -z "$u" ] && continue
    if getent passwd "$u" >/dev/null; then
      users+=("$u")
    else
      echo "prepare.sh: no such user: $u (skipping)" >&2
    fi
  done
fi
if [ ${#users[@]} -eq 0 ]; then
  echo "prepare.sh: no matching users to grant; nothing to do" >&2
  exit 1
fi

echo "prepare.sh: granting access to: ${users[*]}"

# Everything below mirrors dev.sh's share_agent_rules, generalised to
# whatever users were chosen and to this script's own folder.

# The shared group must exist, and root (the folder's owner) belongs in
# it too so files it creates later stay group-shared.
getent group "$GROUP" >/dev/null || groupadd "$GROUP"
in_group root || usermod -aG "$GROUP" root

# Add each chosen user to the group; already-members are left alone.
for u in "${users[@]}"; do
  if in_group "$u"; then
    echo "prepare.sh: $u already in $GROUP"
  else
    usermod -aG "$GROUP" "$u"
    echo "prepare.sh: added $u to $GROUP"
  fi
done

# Fold each granted user's own copy of the folder into the one real
# folder, leaving a symlink behind, so everyone shares one folder
# instead of drifting copies. Done before the permission repair below
# so that repair also fixes the group and mode of any moved-in files.
for u in "${users[@]}"; do
  merge_user "$u"
done

# Let group members step through the folder's parent (root's home) with
# execute only — no read bit, so they still cannot list what else lives
# in there.
[ "$(stat -c %G "$PARENT")" = "$GROUP" ] || chgrp "$GROUP" "$PARENT"
find "$PARENT" -maxdepth 0 -perm -g=x | grep -q . || chmod g+x "$PARENT"

# Also let group members read and run — but not change — the shell
# scripts that live directly in root's home (load.sh, dev.sh and their
# siblings), so a member can run them by their /root path without sudo
# (the home-symlink step below then makes ~/load.sh work too). Each such
# .sh is handed to the group with read+execute and group-write cleared,
# keeping the shared copy root-only to modify. The parent's own read bit
# stays off (set above), so this exposes the named scripts without
# letting members list root's home. Only files that are off-group,
# missing group r/x, or still group-writable are touched, so a rerun
# changes nothing already right; owner and other bits are left alone.
while IFS= read -r -d '' sh; do
  if [ "$(stat -c %G "$sh")" = "$GROUP" ] \
     && find "$sh" -perm -g=r -perm -g=x ! -perm -g=w -print -quit | grep -q .; then
    continue
  fi
  chgrp "$GROUP" "$sh"
  chmod g+rx,g-w "$sh"
done < <(find "$PARENT" -maxdepth 1 -type f -name '*.sh' -print0)

# Give each granted user a findable name for those scripts: a symlink in
# their own home per script, so ~/load.sh works without sudo even though
# root's home itself stays unlistable (see link_home_scripts).
for u in "${users[@]}"; do
  link_home_scripts "$u"
done

# Keep a stray left-arrow press from leaving a Claude session (see
# disable_left_arrow_agents).
for u in "${users[@]}"; do
  disable_left_arrow_agents "$u"
done

for u in "${users[@]}"; do
  home=$(home_of "$u") || continue
  su -s /bin/sh "$u" -c '
    mkdir -p "$1/.claude" "$1/.codex" "$1/.gemini/config" &&
    cp "$2" "$1/.claude/AGENTS.md" &&
    cp "$2" "$1/.codex/AGENTS.md" &&
    cp "$2" "$1/.gemini/config/AGENTS.md"
  ' sh "$home" "$AGENT_TOOLS/tools/template-AGENTS.md" || exit 1
done

# Hand the folder itself to the group read-write, and set the setgid
# bit on its directories so files added later inherit the group. Redone
# only when something is off-group or missing group-write.
if find "$AGENT_TOOLS" \( ! -group "$GROUP" -o ! -perm -g=rw \) -print -quit | grep -q .; then
  chgrp -R "$GROUP" "$AGENT_TOOLS"
  chmod -R g+rwX "$AGENT_TOOLS"
  find "$AGENT_TOOLS" -type d ! -perm -g=s -exec chmod g+s {} +
fi

# When the folder is a git repository, make git itself create new objects
# group-writable too; else a commit made as root leaves object folders that the
# granted users cannot write, until this script runs again. Only the group's
# members (the users granted above) gain from it. Writes the config file
# directly; hence no git safe.directory check stands in the way.
if [ -f "$AGENT_TOOLS/.git/config" ]; then
  git config --file "$AGENT_TOOLS/.git/config" core.sharedRepository group
fi

echo "prepare.sh: done — $AGENT_TOOLS is group-$GROUP and reachable by its members."
echo "prepare.sh: note — a newly added user must start a fresh login before the group takes effect."
