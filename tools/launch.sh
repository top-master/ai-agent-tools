#!/usr/bin/env bash
# launch.sh -- finds the tmux session that runs a Claude Code session, or
# launches that Claude Code session in it, then types a prompt into it.
#
# Usage:
#   launch.sh --find <id> --resume <session-id> [--prompt <text>]
#             [--prompt-file <file>] [-- <claude option>...]
#   launch.sh --agent=codex --find <id> [--resume <session-id>]
#             [--prompt <text>] [--prompt-file <file>]
#
#   --find <id>            names the tmux session (<id>, with each `.` and `:`
#                          as `_`) that runs, or is to run, Claude Code.
#   --resume <session-id>  the Claude Code session to resume (`claude --resume
#                          <session-id>`) when that tmux session is missing,
#                          or shows a shell instead of Claude Code.
#   -p, --prompt <text>    types <text> once ready, then presses Enter. Repeat
#                          this option to send prompts in order.
#   --prompt-file <file>   the same, with the text of <file>: for a long prompt,
#                          or one whose characters are hard to pass as an
#                          argument.
#   --agent=codex          Targets Codex instead of Claude Code.
#   --interrupt            Sends Escape to the running agent session.
#   --interupt             Alias for --interrupt.
#   --escape, --esc        Aliases for --interrupt.
#   --no-goal              Does not resume the Codex goal.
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
RESUME_PROMPTS=()

queue_prompt() {
    # Ignore empty prompts so they cannot trigger a session wait.
    [ -n "$1" ] || return 0
    RESUME_TEXT=$1
    RESUME_PROMPTS+=("$RESUME_TEXT")
}

# Options `claude` launches with: the words after `--`.
CLAUDE_ARGS=()

# The `claude` to launch; see the usage block.
CLAUDE_BIN=${CLAUDE_BIN:-claude}
AGENT=claude
RESUME_GOAL=true
INTERRUPT=false
CODEX_BIN=${CODEX_BIN:-codex}

# Gives a launch that types a prompt this many seconds to wait out a session
# that runs outside the tmux session, while `free-memory.sh --claude` ends it.
ELSEWHERE_WAIT_SECONDS=180

# Finds a running session's process and pane: `claude_session_pid` and
# `claude_session_pane`.
. "$(dirname "$(readlink -f "$0")")/lib/claude-session.sh"
. "$(dirname "$(readlink -f "$0")")/shell-libs/launch-codex.sh"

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

# Returns a tmux pane from scroll mode to its application before typing.
leave_scroll_mode() {
    local target=$1 screen mode pane_id attempt
    screen=$(tmux capture-pane -p -t "$target" 2>/dev/null) \
        || die "cannot read the tmux screen"
    mode=$(tmux display-message -p -t "$target" '#{pane_in_mode}' 2>/dev/null) \
        || die "cannot read the tmux pane mode"
    if [ "$mode" = 1 ]; then
        pane_id=$(tmux display-message -p -t "$target" '#{pane_id}' 2>/dev/null) \
            || die "cannot read the tmux pane id"
        case "$pane_id" in
            %*[!0-9]*|%|[^%]*) die "invalid tmux pane id: $pane_id" ;;
        esac
        for ((attempt=0; attempt<3; attempt++)); do
            # `pane_in_mode` includes tree and clock modes, which reject
            # copy-mode cancellation. Check the mode inside tmux before
            # sending a key so that a mode change cannot send it to the app.
            tmux if-shell -F -t "$pane_id" \
                '#{&&:#{pane_in_mode},#{==:#{pane_mode},copy-mode}}' \
                "send-keys -t $pane_id -X cancel" 2>/dev/null || true
            tmux if-shell -F -t "$pane_id" \
                '#{&&:#{pane_in_mode},#{!=:#{pane_mode},copy-mode}}' \
                "send-keys -t $pane_id Escape" 2>/dev/null || true
            mode=$(tmux display-message -p -t "$target" '#{pane_in_mode}' 2>/dev/null) \
                || die "cannot read the tmux pane mode"
            [ "$mode" = 0 ] && return 0
            [ "$mode" = 1 ] || die "unexpected tmux pane mode: $mode"
            sleep 0.2
        done
        die "cannot leave tmux scroll mode after three attempts"
    elif printf '%s\n' "$screen" | head -n 1 \
        | grep -Eq '\[[0-9]+:[0-9]+\][[:space:]]*$'; then
        die "the screen shows a scroll indicator outside tmux copy mode"
    fi
}

# Succeeds when a `claude` process of this user runs `RESUME_ID`.
claude_runs_session() {
    claude_session_pid "$RESUME_ID" > /dev/null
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
    [ -n "$RESUME_ID" ] \
        || die "$1, and no --resume names a session to launch"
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
    # Wait for another session to exit only when there is text to send.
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
        if [ "$trusted" -eq 0 ] \
            && printf '%s' "$pane" | grep -Eqi "$trust_re"; then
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
# Enter, again while the input box still holds the prompt: an Enter that
# arrives while Claude Code still takes in a long text can be lost. It gives up
# after 5 tries.
type_prompt() {
    local target=$1
    local tries=0
    local marker
    marker=$(printf '%s\n' "$RESUME_TEXT" | sed -n '/[^[:space:]]/{p;q;}' | cut -c1-40)
    tmux send-keys -t "$target" -l "$RESUME_TEXT"
    sleep 1
    while [ "$tries" -lt 5 ]; do
        tmux send-keys -t "$target" Enter
        sleep 2
        input_box_holds "$target" "$marker" || return 0
        tries=$((tries + 1))
    done
}

# Succeeds while the input box of Claude Code in the given tmux target holds
# <text>: the lines between the last two horizontal rules of the screen.
input_box_holds() {
    local target=$1 text=$2
    [ -n "$text" ] || return 1
    tmux capture-pane -p -J -t "$target" 2>/dev/null | awk '
        { lines[NR] = $0 }
        /^[[:space:]]*──────────/ { prev = last; last = NR }
        END { for (i = prev + 1; prev && i < last; ++i) { print lines[i] } }' \
        | grep -qF -- "$text"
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

interrupt_agent() {
    local target=$1 agent=$2 before screen
    leave_scroll_mode "$target"
    if [ "$agent" = codex ]; then
        scan_codex_dialogs "$target"
    fi
    before=$(tmux capture-pane -p -t "$target" 2>/dev/null | sed -E 's/[0-9]+[smh]([[:space:]]|$)/<elapsed>\1/g' || true)
    tmux send-keys -t "$target" Escape || die "cannot interrupt $agent"
    sleep 5
    if [ "$agent" = codex ]; then
        scan_codex_dialogs "$target"
    fi
    screen=$(tmux capture-pane -p -t "$target" 2>/dev/null | sed -E 's/[0-9]+[smh]([[:space:]]|$)/<elapsed>\1/g' || true)
    if [ "$screen" = "$before" ] && printf '%s\n' "$screen" | grep -Eqi 'esc(ape)? (to )?interrupt'; then
        tmux send-keys -t "$target" Escape \
            || die "cannot retry interrupting $agent"
        sleep 0.5
        if [ "$agent" = codex ]; then
            scan_codex_dialogs "$target"
        fi
    fi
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
        --agent) AGENT=${2:-}; shift ;;
        --agent=*) AGENT=${1#--agent=} ;;
        --interrupt|--interupt|--escape|--esc) INTERRUPT=true ;;
        --no-goal) RESUME_GOAL=false ;;
        --pane|--pane-process|--pane-start) shift ;;
        --pane=*|--pane-process=*|--pane-start=*) ;;
        # Accept `-p` and `--prompt` for a separate text argument.
        -p|--prompt)
            # Require a text argument before reading `$2` under `set -u`.
            [ "$#" -ge 2 ] || die "$1 requires text"
            queue_prompt "$2"
            shift
            ;;
        # Keep text after the first equals sign as one prompt.
        --prompt=*) queue_prompt "${1#--prompt=}" ;;
        --prompt-file|--prompt-file=*)
            # Consume another argument only for the separate file name.
            if [ "$1" = --prompt-file ]; then
                file=${2:-}
                shift
            else
                file=${1#--prompt-file=}
            fi
            # Reject unreadable files before queuing their contents.
            [ -r "$file" ] || die "cannot read the prompt file: $file"
            queue_prompt "$(cat "$file")"
            ;;
        --) shift; CLAUDE_ARGS=("$@"); break ;;
        -h|--help) print_usage; exit 0 ;;
        *) print_usage >&2; die "unknown option: $1" ;;
    esac
    shift
done

[ -n "$FIND_ID" ] || die "--find <id> is required"
command -v tmux > /dev/null 2>&1 || die "needs tmux"
if [ "$AGENT" = codex ]; then
    launch_codex
    exit 0
fi
[ "$AGENT" = claude ] || die "unknown agent: $AGENT"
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
elif pane=$(claude_session_pane "$RESUME_ID"); then
    TARGET=$pane
    SESSION=$(tmux display-message -p -t "$TARGET" '#{session_name}')
elif ! tmux has-session -t "=$SESSION" 2>/dev/null; then
    $INTERRUPT && die "no running Claude pane in tmux session $SESSION"
    require_launchable "no tmux session $SESSION"
    tmux new-session -d -s "$SESSION" -c "$PWD"
    start_claude_in "$TARGET"
    started=1
else
    $INTERRUPT && die "no running Claude pane in tmux session $SESSION"
    require_launchable "tmux session $SESSION runs no Claude Code"
    start_claude_in "$TARGET"
    started=1
fi

if $INTERRUPT; then
    interrupt_agent "$TARGET" claude
    exit 0
fi

# Unless the user sees a launched Claude Code start on this terminal, checks
# that it started; then types the prompt once it is ready, never into a shell.
# Check startup before typing or when nobody can see the terminal.
if [ "$started" -eq 1 ] \
    && { [ -n "$RESUME_TEXT" ] || ! on_terminal; }; then
    # Stop if Claude never takes control of the shell.
    wait_for_claude_process "$TARGET" \
        || die "Claude Code did not start in tmux session $SESSION"
fi
# Skip input handling when no prompt was supplied.
if [ -n "$RESUME_TEXT" ]; then
    # Give each queued prompt its own Enter key.
    for RESUME_TEXT in "${RESUME_PROMPTS[@]}"; do
        leave_scroll_mode "$TARGET"
        # Wait for the input box before sending each prompt.
        wait_for_claude_pane "$TARGET" \
            || die "Claude Code did not get ready in tmux session $SESSION"
        type_prompt "$TARGET"
    done
fi

if on_terminal; then
    attach_session "$SESSION"
fi
echo "Claude Code runs in tmux session $SESSION (tmux attach -t $SESSION)."
