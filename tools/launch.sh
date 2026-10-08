#!/usr/bin/env bash
# launch.sh -- finds the tmux session that runs a Claude Code session, or
# launches that Claude Code session in it, then types a prompt into it.
#
# Usage:
#   launch.sh --find <id> --resume <session-id> [--prompt <text>]
#             [--prompt-file <file>] [-- <claude option>...]
#
#   --find <id>            names the tmux session (<id>, with each `.` and `:`
#                          as `_`) that runs, or is to run, Claude Code.
#   --resume <session-id>  the Claude Code session to resume (`claude --resume
#                          <session-id>`) when that tmux session is missing,
#                          or shows a shell instead of Claude Code.
#   --prompt <text>        types <text> into Claude Code once it is ready, then
#                          presses Enter.
#   --prompt-file <file>   the same, with the text of <file>: for a long prompt,
#                          or one whose characters are hard to pass as an
#                          argument.
#   -- <claude option>...  passed to `claude` when it launches (such as
#                          --dangerously-skip-permissions).
#   --help                 print this usage.
#
# CLAUDE_BIN, when set, names the `claude` to launch (a path or a command);
# a tmux pane's shell takes the tmux server's PATH, not the caller's.
#
# It never launches a session that a `claude` process runs elsewhere. When that
# process runs in another tmux pane, the prompt goes to that pane. Outside
# tmux, with a prompt, it first waits up to 3 minutes for that process to end,
# since `free-memory.sh --claude` may be about to end it.
#
# Run under sudo, it runs again as the user that called sudo. Run from a
# terminal, it then attaches to the tmux session (or switches to it inside
# tmux); run without one, it checks that Claude Code started, stays detached
# and prints how to attach.

set -uo pipefail

# Names the tmux session; set from --find.
FIND_ID=""

# The Claude Code session to resume when no Claude Code runs in the tmux
# session; set from --resume.
RESUME_ID=""

# The text typed into Claude Code once it is ready; empty types nothing.
RESUME_TEXT=""

# Options `claude` launches with: the words after `--`.
CLAUDE_ARGS=()

# The `claude` to launch; see the usage block.
CLAUDE_BIN=${CLAUDE_BIN:-claude}

# Gives a launch that types a prompt this many seconds to wait out a session
# that runs outside the tmux session, while `free-memory.sh --claude` ends it.
ELSEWHERE_WAIT_SECONDS=180

# Lets `claude_runs_session` find a session started without `--resume`:
# Claude Code writes one `<pid>.json` there per running process, naming the
# session it runs.
CLAUDE_SESSIONS_DIR=${CLAUDE_CONFIG_DIR:-$HOME/.claude}/sessions

# MARK: Helpers.

# Prints the usage block at the top of this file.
print_usage() {
    sed -n '2,/^$/{s/^# \{0,1\}//;p}' "$0"
}

# Prints the error, then exits with 1.
die() {
    echo "launch.sh: $*" >&2
    exit 1
}

# Prints the command the foreground of the given tmux target's pane runs.
pane_command() {
    tmux display-message -p -t "$1" '#{pane_current_command}' 2>/dev/null
}

# Prints the pid of the `claude` process of this user that runs `RESUME_ID`,
# found by its `--resume` argument or by Claude Code's record of the process;
# the tmux session of `--find` may not hold it. Fails when none runs it.
claude_session_pid() {
    local pid
    for pid in $(pgrep -x -u "$(id -un)" claude); do
        if tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null \
            | grep -qF -- "--resume $RESUME_ID"
        then
            echo "$pid"
            return 0
        fi
        if grep -o '"sessionId" *: *"[^"]*"' \
            "$CLAUDE_SESSIONS_DIR/$pid.json" 2>/dev/null \
            | grep -qF -- "\"$RESUME_ID\""
        then
            echo "$pid"
            return 0
        fi
    done
    return 1
}

# Succeeds when a `claude` process of this user runs `RESUME_ID`.
claude_runs_session() {
    claude_session_pid > /dev/null
}

# Prints the tmux pane (such as `%3`) of the `claude` process that runs
# `RESUME_ID`, as tmux recorded it in that process's environment; fails when
# none runs it, or it runs outside tmux.
#
# The pane counts only when its shell is an ancestor of that process: a
# process started outside tmux can still inherit `TMUX_PANE` from a shell that
# ran in some pane.
claude_session_pane() {
    local pid pane pane_pid parent
    [ -n "$RESUME_ID" ] || return 1
    pid=$(claude_session_pid) || return 1
    pane=$(tr '\0' '\n' < "/proc/$pid/environ" 2>/dev/null \
        | sed -n 's/^TMUX_PANE=//p')
    [ -n "$pane" ] || return 1
    pane_pid=$(tmux display-message -p -t "$pane" '#{pane_pid}' 2>/dev/null) \
        || return 1
    parent=$pid
    while [ -n "$parent" ] && [ "$parent" -gt 1 ]; do
        if [ "$parent" = "$pane_pid" ]; then
            echo "$pane"
            return 0
        fi
        parent=$(awk '/^PPid:/ { print $2 }' "/proc/$parent/status" 2>/dev/null)
    done
    return 1
}

# Succeeds when this run reads from and writes to a terminal, where it then
# attaches to the tmux session.
on_terminal() {
    [ -t 0 ] && [ -t 1 ]
}

# Exits with an error unless `RESUME_ID` names a session to launch that no
# `claude` process runs yet (one that runs in a tmux pane gets the prompt
# there instead); the given text says why a launch is needed.
require_launchable() {
    [ -n "$RESUME_ID" ] || die "$1, and no --resume names a session to launch"
    case $CLAUDE_BIN in
        */*) [ -x "$CLAUDE_BIN" ] || die "cannot run $CLAUDE_BIN" ;;
    esac
    if claude_runs_session && ! wait_for_session_end; then
        die "Claude Code session $RESUME_ID runs outside tmux session" \
            "$SESSION; not starting it twice"
    fi
}

# Waits up to `ELSEWHERE_WAIT_SECONDS` until no `claude` process runs
# `RESUME_ID`, for a launch that types a prompt; fails at once without a
# prompt, as the user then waits on the answer.
wait_for_session_end() {
    local waited=0
    [ -n "$RESUME_TEXT" ] || return 1
    while claude_runs_session; do
        [ "$waited" -lt "$ELSEWHERE_WAIT_SECONDS" ] || return 1
        sleep 1
        waited=$((waited + 1))
    done
    return 0
}

# MARK: Claude pane.

# Waits until the pane of the given tmux target shows Claude Code ready for
# input, and answers the one-time "trust this folder" question on the way
# (option 1, "Yes"); fails after about 30 seconds. The patterns stay loose,
# since the wording of both screens changes between Claude Code releases.
wait_for_claude_pane() {
    local target=$1
    local trust_re='yes,? *i trust this folder|no,? *exit|is this a project you'
    local ready_re='bypass permissions|esc to interrupt|welcome back|for shortcuts|shift\+tab to cycle'
    local trusted=0
    local tries=0
    local pane
    while [ "$tries" -lt 100 ]; do
        pane=$(tmux capture-pane -p -t "$target" 2>/dev/null || true)
        if [ "$trusted" -eq 0 ] && printf '%s' "$pane" | grep -Eqi "$trust_re"; then
            tmux send-keys -t "$target" -l 1
            tmux send-keys -t "$target" Enter
            trusted=1
        fi
        if printf '%s' "$pane" | grep -Eqi "$ready_re"; then
            return 0
        fi
        tries=$((tries + 1))
        sleep 0.3
    done
    return 1
}

# Waits until the foreground of the given tmux target's pane is Claude Code;
# fails after about 30 seconds.
wait_for_claude_process() {
    local tries=0
    while [ "$tries" -lt 100 ]; do
        if [ "$(pane_command "$1")" = claude ]; then
            return 0
        fi
        tries=$((tries + 1))
        sleep 0.3
    done
    return 1
}

# Types `claude --resume` into the shell of the given tmux target and runs it.
# The screen is cleared first; hence `wait_for_claude_pane` reads only the new
# Claude Code, never the last screen of one that ended there.
start_claude_in() {
    local target=$1
    local command
    command=$(printf '%q ' "$CLAUDE_BIN" --resume "$RESUME_ID" \
        "${CLAUDE_ARGS[@]}")
    tmux send-keys -t "$target" -l clear
    tmux send-keys -t "$target" Enter
    tmux send-keys -t "$target" -l "${command% }"
    tmux send-keys -t "$target" Enter
}

# Types `RESUME_TEXT` into Claude Code in the given tmux target, then presses
# Enter.
type_prompt() {
    local target=$1
    tmux send-keys -t "$target" -l "$RESUME_TEXT"
    tmux send-keys -t "$target" Enter
}

# Attaches to the given tmux session, through tmux.sh beside this script when
# it is there (it applies the operator's tmux preferences), else plain tmux.
attach_session() {
    local tmux_sh
    tmux_sh="$(dirname "$(readlink -f "$0")")/tmux.sh"
    if [ -x "$tmux_sh" ]; then
        exec "$tmux_sh" --attach "$1"
    fi
    if [ -n "${TMUX:-}" ]; then
        exec tmux switch-client -t "$1"
    fi
    exec tmux attach -t "$1"
}

# MARK: Main.

# The tmux session and Claude Code belong to the calling user, hence a run
# under sudo hands itself back to that user.
if [ "$(id -u)" -eq 0 ] && [ -n "${SUDO_USER:-}" ]; then
    exec runuser -u "$SUDO_USER" -- "$0" "$@"
fi

while [ "$#" -gt 0 ]; do
    case "$1" in
        --find) FIND_ID=${2:-}; shift ;;
        --find=*) FIND_ID=${1#--find=} ;;
        --resume) RESUME_ID=${2:-}; shift ;;
        --resume=*) RESUME_ID=${1#--resume=} ;;
        --prompt) RESUME_TEXT=${2:-}; shift ;;
        --prompt=*) RESUME_TEXT=${1#--prompt=} ;;
        --prompt-file|--prompt-file=*)
            if [ "$1" = --prompt-file ]; then
                file=${2:-}
                shift
            else
                file=${1#--prompt-file=}
            fi
            [ -r "$file" ] || die "cannot read the prompt file: $file"
            RESUME_TEXT=$(cat "$file")
            ;;
        --) shift; CLAUDE_ARGS=("$@"); break ;;
        -h|--help) print_usage; exit 0 ;;
        *) print_usage >&2; die "unknown option: $1" ;;
    esac
    shift
done

[ -n "$FIND_ID" ] || die "--find <id> is required"
command -v tmux > /dev/null 2>&1 || die "needs tmux"
SESSION=$(printf '%s' "$FIND_ID" | tr '.:' '__')

# Finds the tmux session, and launches Claude Code in it when it does not run
# there; a session that already runs in another tmux pane is used there, and a
# session that runs outside tmux is never started twice.
TARGET="$SESSION:"
started=0
if tmux has-session -t "=$SESSION" 2>/dev/null \
    && [ "$(pane_command "$TARGET")" = claude ]
then
    # Already runs there.
    :
elif pane=$(claude_session_pane); then
    TARGET=$pane
    SESSION=$(tmux display-message -p -t "$TARGET" '#{session_name}')
elif ! tmux has-session -t "=$SESSION" 2>/dev/null; then
    require_launchable "no tmux session $SESSION"
    tmux new-session -d -s "$SESSION" -c "$PWD"
    start_claude_in "$TARGET"
    started=1
else
    require_launchable "tmux session $SESSION runs no Claude Code"
    start_claude_in "$TARGET"
    started=1
fi

# Unless the user sees a launched Claude Code start on this terminal, checks
# that it started; then types the prompt once it is ready, never into a shell.
if [ "$started" -eq 1 ] && { [ -n "$RESUME_TEXT" ] || ! on_terminal; }; then
    wait_for_claude_process "$TARGET" \
        || die "Claude Code did not start in tmux session $SESSION"
fi
if [ -n "$RESUME_TEXT" ]; then
    wait_for_claude_pane "$TARGET" \
        || die "Claude Code did not get ready in tmux session $SESSION"
    type_prompt "$TARGET"
fi

if on_terminal; then
    attach_session "$SESSION"
fi
echo "Claude Code runs in tmux session $SESSION (tmux attach -t $SESSION)."
