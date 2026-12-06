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
#   --prompt <text>        types <text> into Claude Code once it is ready, then
#                          presses Enter.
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
    local target=$1 screen mode
    screen=$(tmux capture-pane -p -t "$target" 2>/dev/null) \
        || die "cannot read the tmux screen"
    mode=$(tmux display-message -p -t "$target" '#{pane_in_mode}' 2>/dev/null) \
        || die "cannot read the tmux pane mode"
    if [ "$mode" = 1 ]; then
        tmux send-keys -t "$target" -X cancel || die "cannot leave tmux scroll mode"
    elif printf '%s\n' "$screen" | head -n 1 | grep -Eq '\[[0-9]+:[0-9]+\][[:space:]]*$'; then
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

codex_pane_process() {
    local pane_pid foreground
    pane_pid=$(tmux display-message -p -t "$1" '#{pane_pid}' 2>/dev/null) || return 1
    foreground=$(ps -o tpgid= -p "$pane_pid" 2>/dev/null | tr -d ' ')
    [ -n "$foreground" ] && [ "$foreground" -gt 0 ] || return 1
    [ "$(ps -o comm= -p "$foreground" 2>/dev/null | tr -d ' ')" = codex ] || return 1
    echo "$foreground"
}

codex_matching_pane() {
    local pane command pid
    [ -n "$RESUME_ID" ] || return 1
    while read -r pane command; do
        [ "$command" = codex ] || continue
        pid=$(codex_pane_process "$pane") || continue
        if tr '\0' '\n' < "/proc/$pid/cmdline" 2>/dev/null | grep -Fxq -- "$RESUME_ID"; then
            echo "$pane"
            return 0
        fi
    done < <(tmux list-panes -a -F '#{pane_id} #{pane_current_command}' 2>/dev/null)
    return 1
}

codex_session_process() {
    local pid
    [ -n "$RESUME_ID" ] || return 1
    while read -r pid; do
        if tr '\0' '\n' < "/proc/$pid/cmdline" 2>/dev/null | grep -Fxq -- "$RESUME_ID"; then
            echo "$pid"
            return 0
        fi
    done < <(pgrep -x -u "$(id -un)" codex || true)
    return 1
}

codex_dialog_options() {
    local target=$1 choice=${2:-} options selected wanted offset
    options=$(tmux capture-pane -p -t "$target" 2>/dev/null | tail -24 | awk '
        /^[[:space:]│]*(›|❯|>)?[[:space:]]*[0-9]+[.)][[:space:]]+/ {
            line = $0
            selected = line ~ /^[[:space:]│]*(›|❯|>)/
            sub(/^[[:space:]│]*(›|❯|>)?[[:space:]]*/, "", line)
            sub(/^[0-9]+[.)][[:space:]]+/, "", line)
            sub(/[[:space:]│]+$/, "", line)
            sub(/[[:space:]][[:space:]].*$/, "", line)
            print selected "\t" line
        }')
    if [ -z "$choice" ]; then
        printf '%s\n' "$options"
        return 0
    fi
    selected=$(printf '%s\n' "$options" | awk -F '\t' '$1 == 1 {print NR; exit}')
    wanted=$(printf '%s\n' "$options" | awk -F '\t' -v choice="$choice" '$2 == choice {print NR; exit}')
    [ -n "$selected" ] && [ -n "$wanted" ] || return 1
    offset=$((wanted - selected))
    while [ "$offset" -gt 0 ]; do
        tmux send-keys -t "$target" Down || return 1
        offset=$((offset - 1))
    done
    while [ "$offset" -lt 0 ]; do
        tmux send-keys -t "$target" Up || return 1
        offset=$((offset + 1))
    done
    tmux send-keys -t "$target" Enter
}

scan_codex_dialogs() {
    local target=$1 screen options mapping key choice attempt
    shift
    set -- "$@" 'Update available=Skip until next version' 'Leave paused=Leave paused' 'Replace current goal=Keep the current goal'
    for ((attempt=0; attempt<4; attempt++)); do
        screen=$(tmux capture-pane -p -t "$target" 2>/dev/null | tail -24 || true)
        options=$(codex_dialog_options "$target")
        if [ "$(printf '%s\n' "$options" | awk -F '\t' '$1 == 0 || $1 == 1 {n++} END {print n+0}')" -lt 2 ] \
            || ! printf '%s\n' "$options" | awk -F '\t' '$1 == 1 {found=1} END {exit !found}' \
            || ! printf '%s\n' "$screen" | grep -Eqi 'press enter|enter continue|esc (to )?(cancel|close|go back)'; then
            return 0
        fi
        [ "$attempt" -lt 3 ] || die "Codex dialog did not close"
        choice=
        for mapping in "$@"; do
            key=${mapping%%=*}
            if printf '%s\n' "$screen" | grep -Fiq -- "$key"; then
                choice=${mapping#*=}
                break
            fi
        done
        if [ -n "$choice" ]; then
            codex_dialog_options "$target" "$choice" || die "cannot select Codex dialog option: $choice"
        else
            tmux send-keys -t "$target" Escape || die "cannot dismiss the Codex dialog"
        fi
        sleep 0.5
    done
}

codex_draft() {
    local target=$1
    tmux capture-pane -p -J -t "$target" 2>/dev/null | awk '
        { lines[NR] = $0 }
        /^[[:space:]]*──────────/ { previous = last; last = NR }
        END { for (i = previous + 1; previous && i < last; ++i) print lines[i] }' \
        | sed -e 's/^[[:space:]]*›[[:space:]]*//' \
              -e '/^[[:space:]]*Ask Codex to do anything[[:space:]]*$/d' \
              -e '/^[[:space:]]*$/d'
}

type_codex_notification() {
    local target=$1 text=$2 compact expected visible matched offset count char chunk retries=0 previous_matched=-1
    compact=$(printf '%s' "$text" | tr -d '[:space:]')
    offset=0
    while [ "$offset" -lt "${#text}" ]; do
        chunk=${text:offset:20}
        tmux send-keys -t "$target" -l -- "$chunk" || die "cannot type the Codex notification"
        sleep 0.2
        scan_codex_dialogs "$target"
        visible=$(codex_draft "$target" | tr -d '[:space:]')
        [[ "$visible" == *'#:autonotify;'* ]] || die "Codex notification prefix disappeared"
        visible=${visible##*#:autonotify;}
        expected=${compact:0:${#visible}}
        [ "$visible" = "$expected" ] || die "Codex notification draft changed while typing"
        matched=${#visible}
        expected=$(printf '%s' "${text:0:offset+${#chunk}}" | tr -d '[:space:]')
        if [ "$visible" = "$expected" ]; then
            offset=$((offset + ${#chunk}))
            previous_matched=$matched
            retries=0
            continue
        fi
        count=0
        offset=0
        while [ "$offset" -lt "${#text}" ] && [ "$count" -lt "$matched" ]; do
            char=${text:offset:1}
            case "$char" in [[:space:]]) ;; *) count=$((count + 1)) ;; esac
            offset=$((offset + 1))
        done
        if [ "$matched" -eq "${#compact}" ]; then
            break
        fi
        if [ "$matched" -eq "${previous_matched:--1}" ]; then
            retries=$((retries + 1))
            [ "$retries" -lt 10 ] || die "Codex notification stopped advancing"
        else
            retries=0
        fi
        previous_matched=$matched
    done
    scan_codex_dialogs "$target"
}

submit_codex_draft() {
    local target=$1 marker=$2 attempt screen
    marker=$(printf '%s' "$marker" | tr -d '[:space:]')
    for ((attempt=0; attempt<5; attempt++)); do
        tmux send-keys -t "$target" Enter || return 1
        sleep 2
        scan_codex_dialogs "$target"
        screen=$(codex_draft "$target" | tr -d '[:space:]')
        if [[ "$screen" != *"$marker"* ]]; then
            return 0
        fi
    done
    return 1
}

wait_for_codex_draft() {
    local target=$1 wait_empty=${2:-false} draft previous cursor previous_cursor changed_at now tries before after started
    CODEX_HAS_DRAFT=false
    draft=$(codex_draft "$target")
    if [ -z "$draft" ] && ! $wait_empty; then
        return 0
    fi
    [ -z "$draft" ] || CODEX_HAS_DRAFT=true
    previous=$draft
    previous_cursor=$(tmux display-message -p -t "$target" '#{cursor_x}:#{cursor_y}')
    started=$(date +%s)
    changed_at=$started
    while :; do
        case "$draft" in
            *.) break ;;
        esac
        sleep 1
        draft=$(codex_draft "$target")
        cursor=$(tmux display-message -p -t "$target" '#{cursor_x}:#{cursor_y}')
        now=$(date +%s)
        if [ "$draft" != "$previous" ] || [ "$cursor" != "$previous_cursor" ]; then
            previous=$draft
            previous_cursor=$cursor
            changed_at=$now
            if [ -z "$draft" ] && ! $wait_empty; then
                CODEX_HAS_DRAFT=false
                if [ -n "${CODEX_DRAFT_WAIT_LOG:-}" ]; then
                    printf '%s\n' "$((now - started))" >> "$CODEX_DRAFT_WAIT_LOG"
                fi
                return 0
            fi
        fi
        [ $((now - changed_at)) -lt 9 ] || break
    done
    if [ -z "$draft" ]; then
        CODEX_HAS_DRAFT=false
        if [ -n "${CODEX_DRAFT_WAIT_LOG:-}" ]; then
            printf '%s\n' "$((now - started))" >> "$CODEX_DRAFT_WAIT_LOG"
        fi
        return 0
    fi
    CODEX_HAS_DRAFT=true
    for ((tries=0; tries<100; tries++)); do
        before=$(tmux display-message -p -t "$target" '#{cursor_x}:#{cursor_y}')
        tmux send-keys -t "$target" Down || die "cannot move to the end of the Codex draft"
        sleep 0.1
        after=$(tmux display-message -p -t "$target" '#{cursor_x}:#{cursor_y}')
        [ "$before" != "$after" ] || break
    done
    tmux send-keys -t "$target" End || die "cannot move to the end of the Codex draft"
    if [ -n "${CODEX_DRAFT_WAIT_LOG:-}" ]; then
        printf '%s\n' "$(( $(date +%s) - started ))" >> "$CODEX_DRAFT_WAIT_LOG"
    fi
}

launch_codex() {
    local target="" command tries screen marker found="" candidate candidate_command
    if [ -n "$RESUME_ID" ]; then
        local source_dir binary
        source_dir="$(dirname "$(readlink -f "$0")")/codex-parent-session"
        binary="${XDG_CACHE_HOME:-$HOME/.cache}/agent-tools/codex-parent-session/codex-parent-session"
        if [ ! -x "$binary" ] || [ "$source_dir/main.cpp" -nt "$binary" ] \
            || [ "$source_dir/codex-parent-session.pro" -nt "$binary" ]; then
            "$source_dir/build.sh" >&2 || die "cannot build the Codex parent session resolver"
        fi
        RESUME_ID=$("$binary" "$RESUME_ID") || die "cannot resolve the Codex parent session"
    fi
    SESSION=$(printf '%s' "$FIND_ID" | tr '.:' '__')
    if tmux has-session -t "=$SESSION" 2>/dev/null; then
        if [ "$(pane_command "$SESSION:")" = codex ]; then
            target="$SESSION:"
        else
            while read -r candidate candidate_command; do
                [ "$candidate_command" = codex ] || continue
                [ -z "$found" ] || die "multiple Codex windows in tmux session $SESSION"
                found=$candidate
            done < <(tmux list-panes -s -t "=$SESSION" -F '#{pane_id} #{pane_current_command}' 2>/dev/null)
            target=$found
        fi
    fi
    if [ -z "$target" ]; then
        target=$(codex_matching_pane || true)
    fi
    if [ -z "$target" ]; then
        $INTERRUPT && die "no running Codex pane in tmux session $SESSION"
        if codex_session_process >/dev/null; then
            die "Codex session $RESUME_ID is already running outside an identifiable tmux pane"
        fi
        [ -n "$RESUME_ID" ] || die "--resume <session-id> is required to start Codex"
        if ! tmux has-session -t "=$SESSION" 2>/dev/null; then
            tmux new-session -d -s "$SESSION" -c "$PWD" || die "cannot create tmux session $SESSION"
        fi
        target="$SESSION:"
        case $(pane_command "$target") in
            sh|bash|zsh|fish) ;;
            *) die "tmux target $target is not an idle shell" ;;
        esac
        leave_scroll_mode "$target"
        command=$(printf '%q ' "$CODEX_BIN" resume "$RESUME_ID" --yolo "${CLAUDE_ARGS[@]}")
        tmux send-keys -t "$target" -l "${command% }" || die "cannot start Codex"
        tmux send-keys -t "$target" Enter || die "cannot start Codex"
        for ((tries=0; tries<100; tries++)); do
            if [ "$(pane_command "$target")" = codex ]; then
                break
            fi
            sleep 0.3
        done
        [ "$(pane_command "$target")" = codex ] || die "Codex did not start in $target"
        for ((tries=0; tries<100; tries++)); do
            screen=$(tmux capture-pane -p -t "$target" 2>/dev/null || true)
            scan_codex_dialogs "$target"
            screen=$(tmux capture-pane -p -t "$target" 2>/dev/null || true)
            if printf '%s\n' "$screen" | grep -q '›'; then
                break
            fi
            sleep 0.3
        done
        [ "$tries" -lt 100 ] || die "Codex did not become ready in $target"
    fi
    target=$(tmux display-message -p -t "$target" '#{pane_id}') \
        || die "cannot resolve the Codex notification pane"
    echo "Codex notification target: $target"
    leave_scroll_mode "$target"
    if $INTERRUPT; then
        interrupt_agent "$target" codex
        return 0
    fi
    scan_codex_dialogs "$target"
    screen=$(tmux capture-pane -p -t "$target" 2>/dev/null | tail -12 | tr '\n' ' ' || true)
    if [[ "$screen" == *"This sub-agent is controlled by its parent"* ]]; then
        tmux send-keys -t "$target" Escape || die "cannot leave the Codex sub-agent view"
        sleep 1
        screen=$(tmux capture-pane -p -t "$target" 2>/dev/null | tail -12 | tr '\n' ' ' || true)
        [[ "$screen" != *"This sub-agent is controlled by its parent"* ]] \
            || die "Codex still shows a sub-agent with direct input disabled"
    fi
    CODEX_HAS_DRAFT=false
    if [ -n "$RESUME_TEXT" ]; then
        RESUME_TEXT=$(printf '%s\n' "$RESUME_TEXT" | sed -E 's/ Run folder: `[^`]*`\.//')
        wait_for_codex_draft "$target" || die "cannot wait for the Codex draft"
    fi
    if [ -n "$RESUME_TEXT" ]; then
        if ! $CODEX_HAS_DRAFT; then
            wait_for_codex_draft "$target" || die "cannot wait for the Codex draft"
        fi
        if [[ "$RESUME_TEXT" == '#:'* ]]; then
            while :; do
                scan_codex_dialogs "$target"
                tmux send-keys -t "$target" -l ' #: auto notify; ' \
                    || die "cannot type the Codex notification prefix"
                for ((tries=0; tries<10; tries++)); do
                    sleep 0.2
                    scan_codex_dialogs "$target"
                    screen=$(codex_draft "$target")
                    if [[ "$screen" == *'#: auto notify;'* ]]; then
                        break
                    fi
                done
                if [ "$tries" -ge 10 ]; then
                    echo "Codex notification prefix was removed or not visible in $target; waiting to retry."
                    wait_for_codex_draft "$target" true || die "cannot wait for the Codex draft"
                    continue
                fi
                sleep 5
                scan_codex_dialogs "$target"
                if [ -n "${CODEX_DRAFT_WAIT_LOG:-}" ]; then
                    printf '5\n' >> "$CODEX_DRAFT_WAIT_LOG"
                fi
                screen=$(codex_draft "$target")
                if [[ "$screen" == *'#: auto notify;'* ]]; then
                    break
                fi
                echo "Codex notification prefix was removed from $target; waiting to retry."
                wait_for_codex_draft "$target" true || die "cannot wait for the Codex draft"
            done
            RESUME_TEXT=${RESUME_TEXT:2}
            RESUME_TEXT=${RESUME_TEXT# }
        elif $CODEX_HAS_DRAFT; then
            RESUME_TEXT=" $RESUME_TEXT"
        fi
        if [[ "$screen" == *'#: auto notify;'* ]]; then
            type_codex_notification "$target" "$RESUME_TEXT"
        else
            tmux send-keys -t "$target" -l "$RESUME_TEXT" || die "cannot type the Codex prompt"
        fi
        marker=$(printf '%s\n' "$RESUME_TEXT" | awk 'NF { line=$0 } END { print line }' | tail -c 36 | tr -d '[:space:]')
        for ((tries=0; tries<30; tries++)); do
            scan_codex_dialogs "$target"
            screen=$(codex_draft "$target" | tr -d '[:space:]')
            if [[ "$screen" == *"$marker"* ]]; then
                break
            fi
            sleep 1
        done
        [ "$tries" -lt 30 ] || die "Codex notification did not appear in the draft"
        sleep 2
        submit_codex_draft "$target" "$marker" || die "Codex notification remains in the draft"
    fi
    if $RESUME_GOAL; then
        tmux send-keys -t "$target" -l "/goal resume" || die "cannot type the Codex goal command"
        sleep 2
        submit_codex_draft "$target" '/goal resume' || die "Codex goal command remains in the draft"
        echo "Codex goal resume submitted."
    fi
    echo "Codex prompt delivered."
}

interrupt_agent() {
    local target=$1 agent=$2 screen
    leave_scroll_mode "$target"
    if [ "$agent" = codex ]; then
        scan_codex_dialogs "$target"
    fi
    tmux send-keys -t "$target" Escape || die "cannot interrupt $agent"
    sleep 5
    if [ "$agent" = codex ]; then
        scan_codex_dialogs "$target"
    fi
    screen=$(tmux capture-pane -p -t "$target" 2>/dev/null || true)
    if printf '%s\n' "$screen" | grep -Eqi 'esc(ape)? (to )?interrupt'; then
        tmux send-keys -t "$target" Escape || die "cannot retry interrupting $agent"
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
if [ "$started" -eq 1 ] && { [ -n "$RESUME_TEXT" ] || ! on_terminal; }; then
    wait_for_claude_process "$TARGET" \
        || die "Claude Code did not start in tmux session $SESSION"
fi
if [ -n "$RESUME_TEXT" ]; then
    leave_scroll_mode "$TARGET"
    wait_for_claude_pane "$TARGET" \
        || die "Claude Code did not get ready in tmux session $SESSION"
    type_prompt "$TARGET"
fi

if on_terminal; then
    attach_session "$SESSION"
fi
echo "Claude Code runs in tmux session $SESSION (tmux attach -t $SESSION)."
