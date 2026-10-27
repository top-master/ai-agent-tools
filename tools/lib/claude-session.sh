# claude-session.sh -- finds the process and the tmux pane of a running Claude
# Code session, by its session id. Sourced by the tools beside this folder.

# Lets `claude_session_pid` find a session started without `--resume`: Claude
# Code writes one `<pid>.json` there per running process, naming the session
# it runs.
CLAUDE_SESSIONS_DIR=${CLAUDE_SESSIONS_DIR:-${CLAUDE_CONFIG_DIR:-$HOME/.claude}/sessions}

# Usage: claude_session_pid <session-id>
#
# Prints the pid of the `claude` process of this user that runs <session-id>,
# found by its `--resume` argument or by Claude Code's record of the process.
# Fails when none runs it.
claude_session_pid() {
    local session=$1 pid
    [ -n "$session" ] || return 1
    for pid in $(pgrep -x -u "$(id -un)" claude); do
        if tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null \
            | grep -qF -- "--resume $session"
        then
            echo "$pid"
            return 0
        fi
        if grep -o '"sessionId" *: *"[^"]*"' \
            "$CLAUDE_SESSIONS_DIR/$pid.json" 2>/dev/null \
            | grep -qF -- "\"$session\""
        then
            echo "$pid"
            return 0
        fi
    done
    return 1
}

# Usage: claude_session_pane <session-id>
#
# Prints the tmux pane (such as `%3`) of the `claude` process that runs
# <session-id>, as tmux recorded it in that process's environment; fails when
# none runs it, or it runs outside tmux.
#
# The pane counts only when its shell is an ancestor of that process: a
# process started outside tmux can still inherit `TMUX_PANE` from a shell that
# ran in some pane.
claude_session_pane() {
    local pid pane pane_pid parent
    pid=$(claude_session_pid "$1") || return 1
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
