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
    if [[ "$choice" == '~'* ]]; then
        wanted=$(printf '%s\n' "$options" | awk -F '\t' -v pattern="${choice#\~}" 'tolower($2) ~ pattern {print NR; exit}')
    else
        wanted=$(printf '%s\n' "$options" | awk -F '\t' -v choice="$choice" '$2 == choice {print NR; exit}')
    fi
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
    local target=$1 screen options mapping key choice
    local attempt max_attempts=3 last_error=
    shift
    # IMPORTANT: Match the option text as well as the dialog title.
    set -- "$@" 'Update available=Skip until next version' '~resume paused goal=~^leave paused([[:space:]]|$)' '~leave paused=~^leave paused([[:space:]]|$)' 'Leave paused=Leave paused' 'Replace current goal=Keep the current goal' '~use.*session.*(dir|folder)=~use.*session.*(dir|folder)'
    for ((attempt=0; attempt<=max_attempts; attempt++)); do
        screen=$(tmux capture-pane -p -t "$target" 2>/dev/null | tail -24 || true)
        options=$(codex_dialog_options "$target")
        if [ "$(printf '%s\n' "$options" | awk -F '\t' '$1 == 0 || $1 == 1 {n++} END {print n+0}')" -lt 2 ] \
            || ! printf '%s\n' "$options" | awk -F '\t' '$1 == 1 {found=1} END {exit !found}' \
            || { ! printf '%s\n' "$screen" | grep -Eqi 'press enter|enter.*(confirm|continue|select)|esc (to )?(cancel|close|go back|back)' \
                && ! { printf '%s\n' "$options" | grep -Eqi 'leave paused' \
                    && printf '%s\n' "$options" | grep -Eqi 'resume'; }; }; then
            return 0
        fi
        # IMPORTANT: Fail when the dialog option cannot be selected.
        [ "$attempt" -lt "$max_attempts" ] \
            || die "Codex dialog did not close${last_error:+: $last_error}"
        choice=
        for mapping in "$@"; do
            key=${mapping%%=*}
            if { [[ "$key" == '~'* ]] && printf '%s\n' "$screen" | grep -Eqi -- "${key#\~}"; } \
                || { [[ "$key" != '~'* ]] && printf '%s\n' "$screen" | grep -Fiq -- "$key"; }; then
                choice=${mapping#*=}
                break
            fi
        done
        if [ -n "$choice" ]; then
            if ! codex_dialog_options "$target" "$choice"; then
                last_error="Failed to select the dialog's \"$choice\" option"
                sleep 0.5
                continue
            fi
        else
            tmux send-keys -t "$target" Escape || die "cannot dismiss the Codex dialog"
        fi
        last_error=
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

codex_cursor_area() {
    local target=$1 cursor_x cursor_y
    read -r cursor_x cursor_y < <(tmux display-message -p -t "$target" '#{cursor_x} #{cursor_y}')
    tmux capture-pane -p -t "$target" 2>/dev/null | awk -v x="$cursor_x" -v y="$cursor_y" '
        NR <= y + 1 {
            line = $0
            if (NR == y + 1) line = substr(line, 1, x)
            if (line ~ /^[[:space:]]*──────────/) boundary = 1
            text = text line
        }
        END { if (!boundary) print text }' | tr -d '[:space:]'
}

codex_draft_before_cursor() {
    local target=$1 cursor_x cursor_y
    read -r cursor_x cursor_y < <(tmux display-message -p -t "$target" '#{cursor_x} #{cursor_y}')
    tmux capture-pane -p -t "$target" 2>/dev/null | awk -v x="$cursor_x" -v y="$cursor_y" '
        NR <= y + 1 {
            line = $0
            if (NR == y + 1) line = substr(line, 1, x)
            if (line ~ /^[[:space:]]*──────────/) { text = ""; next }
            text = text line
        }
        END { print text }' | tr -d '[:space:]'
}

# Wait for the terminal to render the sent chunk before deciding which part
# needs to be retried. A stale capture must not cause the same keys to be sent
# twice while the first copy is still being processed.
codex_notification_after_typing() {
    local target=$1 expected=$2 visible previous= stable=0 attempt
    for ((attempt=0; attempt<20; attempt++)); do
        scan_codex_dialogs "$target"
        visible=$(codex_draft "$target" | tr -d '[:space:]')
        if [[ "$visible" == *'#:autonotify;'* ]] \
            && [ "${visible##*#:autonotify;}" = "$expected" ]; then
            printf '%s' "$visible"
            return
        fi
        if [ "$visible" = "$previous" ]; then
            stable=$((stable + 1))
        else
            previous=$visible
            stable=0
        fi
        [ "$stable" -lt 5 ] || break
        sleep 0.2
    done
    printf '%s' "$visible"
}

type_codex_notification() {
    local target=$1 text=$2 compact expected visible matched offset count char chunk retries=0 previous_matched=-1
    local cursor_area candidate suffix upper
    compact=$(printf '%s' "$text" | tr -d '[:space:]')
    offset=0
    while [ "$offset" -lt "${#text}" ]; do
        chunk=${text:offset:20}
        scan_codex_dialogs "$target"
        tmux send-keys -t "$target" -l -- "$chunk" || die "cannot type the Codex notification"
        expected=$(printf '%s' "${text:0:offset+${#chunk}}" | tr -d '[:space:]')
        visible=$(codex_notification_after_typing "$target" "$expected")
        if [[ "$visible" != *'#:autonotify;'* ]]; then
            cursor_area=$(codex_draft_before_cursor "$target" 2>/dev/null || true)
            [ -n "$cursor_area" ] || cursor_area=$(codex_cursor_area "$target")
            upper=$(printf '%s' "${text:0:offset+${#chunk}}" | tr -d '[:space:]')
            matched=-1
            if [ -n "$cursor_area" ]; then
                for ((candidate=${#upper}; candidate>=12; candidate--)); do
                    count=$candidate
                    [ "$count" -le 32 ] || count=32
                    suffix=${compact:candidate-count:count}
                    if [[ "$cursor_area" == *"$suffix" ]]; then
                        matched=$candidate
                        break
                    fi
                done
            fi
            if [ "$matched" -lt 0 ]; then
                echo "Codex notification prefix disappeared; retrying after the draft is clear." >&2
                return 2
            fi
            visible=${compact:0:matched}
        else
            visible=${visible##*#:autonotify;}
        fi
        expected=${compact:0:${#visible}}
        if [ "$visible" != "$expected" ]; then
            cursor_area=$(codex_draft_before_cursor "$target")
            if [[ "$cursor_area" == *'#:autonotify;'* ]]; then
                cursor_area=${cursor_area##*#:autonotify;}
                expected=${compact:0:${#cursor_area}}
                if [ "$cursor_area" = "$expected" ]; then
                    visible=$cursor_area
                else
                    echo "Codex notification draft changed while typing; waiting for its removal." >&2
                    return 2
                fi
            else
                echo "Codex notification draft changed while typing; waiting for its removal." >&2
                return 2
            fi
        fi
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

codex_transcript() {
    tmux capture-pane -p -J -t "$1" 2>/dev/null | awk '
        { lines[NR] = $0 }
        /^[[:space:]]*──────────/ { previous = last; last = NR }
        END { for (i = 1; previous && i < previous; ++i) print lines[i] }'
}

codex_transcript_count() {
    local target=$1 evidence=$2 transcript count=0
    [ -n "$evidence" ] || return 1
    transcript=$(codex_transcript "$target" | tr -d '[:space:]`') || return 1
    while [[ "$transcript" == *"$evidence"* ]]; do
        transcript=${transcript#*"$evidence"}
        count=$((count + 1))
    done
    printf '%s\n' "$count"
}

submit_codex_draft() {
    local target=$1 marker=$2 evidence=${3:-} attempt screen sent=false
    local baseline=0 occurrences
    marker=$(printf '%s' "$marker" | tr -d '[:space:]')
    evidence=$(printf '%s' "$evidence" | tr -d '[:space:]`')
    [ -n "$marker" ] || return 1
    for ((attempt=0; attempt<6; attempt++)); do
        scan_codex_dialogs "$target"
        screen=$(codex_draft "$target" | tr -d '[:space:]') || return 1
        # IMPORTANT: Confirm the missing draft reached the transcript after Enter.
        if [[ "$screen" != *"$marker"* ]] && $sent && [ -n "$evidence" ]; then
            occurrences=$(codex_transcript_count "$target" "$evidence") \
                || return 1
            [ "$occurrences" -le "$baseline" ] || return 0
        fi
        if [[ "$screen" == *"$marker" ]]; then
            [ "$attempt" -lt 5 ] || return 1
            if ! $sent && [ -n "$evidence" ]; then
                baseline=$(codex_transcript_count "$target" "$evidence") || return 1
            fi
            tmux send-keys -t "$target" Enter || return 1
            sent=true
        elif $sent; then
            if [ -n "$evidence" ]; then
                occurrences=$(codex_transcript_count "$target" "$evidence") || return 1
                [ "$occurrences" -le "$baseline" ] || return 0
            fi
            # IMPORTANT: The empty-prompt hint confirms that Enter was sent.
            if tmux capture-pane -p -t "$target" 2>/dev/null \
                    | grep -Eq '^[[:space:]]*›[[:space:]]*Ask Codex to do anything'; then
                return 0
            fi
        fi
        [ "$attempt" -eq 5 ] || sleep 2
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

wait_for_notification_removal() {
    local target=$1 draft
    while :; do
        scan_codex_dialogs "$target"
        draft=$(codex_draft "$target")
        if [[ "$draft" != *'#: auto notify;'* ]]; then
            wait_for_codex_draft "$target" true
            return
        fi
        sleep 1
    done
}

confirm_codex_goal() {
    local prompt=$1
    local session_id=${RESUME_ID:-${CODEX_THREAD_ID:-${CODEX_SESSION_ID:-}}}
    local attempt
    [ -n "$session_id" ] || die "cannot verify the Codex goal without a session ID"
    for ((attempt=0; attempt<30; attempt++)); do
        if python3 - "$session_id" "$prompt" <<'PY'
import os
import sqlite3
import sys

session, prompt = sys.argv[1:]
home = os.path.expanduser(os.environ.get("CODEX_HOME", "~/.codex"))
try:
    db = sqlite3.connect("file:" + os.path.join(home, "goals_1.sqlite") + "?mode=ro", uri=True)
    row = db.execute("SELECT objective, status FROM thread_goals WHERE thread_id = ?", (session,)).fetchone()
except sqlite3.Error:
    sys.exit(1)
if prompt == "/goal clear":
    sys.exit(0 if row is None else 1)
if prompt == "/goal resume":
    sys.exit(0 if row and row[1] == "active" else 1)
if prompt == "/goal pause":
    sys.exit(0 if row and row[1] == "paused" else 1)
sys.exit(0 if row and row[0] == prompt[len("/goal "):] else 1)
PY
        then
            return 0
        fi
        sleep 1
    done
    die "Codex did not confirm the requested goal change"
}

launch_codex() {
    local target="" command tries screen found="" candidate candidate_command
    # Resolve a supplied session ID to its parent before resuming.
    if [ -n "$RESUME_ID" ]; then
        local source_dir binary
        source_dir="$(dirname "$(readlink -f "$0")")/codex-parent-session"
        binary="${XDG_CACHE_HOME:-$HOME/.cache}/agent-tools/codex-parent-session/codex-parent-session"
        # Rebuild a missing resolver or one older than its inputs.
        if [ ! -x "$binary" ] || [ "$source_dir/main.cpp" -nt "$binary" ] \
            || [ "$source_dir/codex-parent-session.pro" -nt "$binary" ]; then
            # Check for a cached resolver if the rebuild fails.
            if ! "$source_dir/build.sh" >&2; then
                # Stop if no executable remains for resolving the parent.
                [ -x "$binary" ] \
                    || die "cannot build the Codex parent session resolver"
                echo "Using the cached Codex parent session resolver." >&2
            fi
        fi
        # Stop if the target session cannot be identified.
        RESUME_ID=$("$binary" "$RESUME_ID") || die "cannot resolve the Codex parent session"
    fi
    SESSION=$(printf '%s' "$FIND_ID" | tr '.:' '__')
    # Search the requested session first when it exists.
    if tmux has-session -t "=$SESSION" 2>/dev/null; then
        # Prefer the active pane when it already runs Codex.
        if [ "$(pane_command "$SESSION:")" = codex ]; then
            target="$SESSION:"
        else
            # Inspect other panes when the active pane runs another program.
            while read -r candidate candidate_command; do
                # Skip panes where Codex is not in the foreground.
                [ "$candidate_command" = codex ] || continue
                # Reject ambiguous matches to avoid typing in another session.
                [ -z "$found" ] || die "multiple Codex windows in tmux session $SESSION"
                found=$candidate
            done < <(tmux list-panes -s -t "=$SESSION" -F '#{pane_id} #{pane_current_command}' 2>/dev/null)
            target=$found
        fi
    fi
    # Look up the resume ID if the session name yielded no pane.
    if [ -z "$target" ]; then
        target=$(codex_matching_pane || true)
    fi
    # Start Codex only when neither lookup found a pane.
    if [ -z "$target" ]; then
        # An interrupt requires an existing recipient.
        $INTERRUPT && die "no running Codex pane in tmux session $SESSION"
        # Avoid starting a second copy of a running session.
        if codex_session_process >/dev/null; then
            die "Codex session $RESUME_ID is already running outside an identifiable tmux pane"
        fi
        # Require an ID to resume the intended conversation.
        [ -n "$RESUME_ID" ] || die "--resume <session-id> is required to start Codex"
        # Create a tmux session only if its name is free.
        if ! tmux has-session -t "=$SESSION" 2>/dev/null; then
            # Stop if tmux cannot provide a session for the launch.
            tmux new-session -d -s "$SESSION" -c "$PWD" || die "cannot create tmux session $SESSION"
        fi
        target="$SESSION:"
        # Only a recognized shell can receive the launch command.
        case $(pane_command "$target") in
            sh|bash|zsh|fish) ;;
            *) die "tmux target $target is not an idle shell" ;;
        esac
        leave_scroll_mode "$target"
        command=$(printf '%q ' "$CODEX_BIN" resume "$RESUME_ID" --yolo "${CLAUDE_ARGS[@]}")
        # Stop before Enter if tmux failed to type the command.
        tmux send-keys -t "$target" -l "${command% }" || die "cannot start Codex"
        # Stop if tmux could not submit the launch command.
        tmux send-keys -t "$target" Enter || die "cannot start Codex"
        # Bound the wait for Codex to take over the pane.
        for ((tries=0; tries<100; tries++)); do
            # End the startup wait once Codex owns the pane.
            if [ "$(pane_command "$target")" = codex ]; then
                break
            fi
            sleep 0.3
        done
        # Confirm the foreground process before handling dialogs.
        [ "$(pane_command "$target")" = codex ] || die "Codex did not start in $target"
        # Bound the wait for the input box after startup.
        for ((tries=0; tries<100; tries++)); do
            screen=$(tmux capture-pane -p -t "$target" 2>/dev/null || true)
            scan_codex_dialogs "$target"
            screen=$(tmux capture-pane -p -t "$target" 2>/dev/null || true)
            # A visible prompt ends the wait for input readiness.
            if printf '%s\n' "$screen" | grep -q '›'; then
                break
            fi
            sleep 0.3
        done
        # Stop if the prompt never appeared.
        [ "$tries" -lt 100 ] || die "Codex did not become ready in $target"
    fi
    # Pin the pane ID so switching windows cannot redirect input.
    target=$(tmux display-message -p -t "$target" '#{pane_id}') \
        || die "cannot resolve the Codex notification pane"
    echo "Codex notification target: $target"
    leave_scroll_mode "$target"
    # Finish an interrupt without sending prompts or resuming a goal.
    if $INTERRUPT; then
        interrupt_agent "$target" codex
        return 0
    fi
    scan_codex_dialogs "$target"
    screen=$(tmux capture-pane -p -t "$target" 2>/dev/null | tail -12 | tr '\n' ' ' || true)
    # Leave a read-only sub-agent view before typing.
    if [[ "$screen" == *"This sub-agent is controlled by its parent"* ]]; then
        # Stop if tmux cannot send Escape to the sub-agent view.
        tmux send-keys -t "$target" Escape || die "cannot leave the Codex sub-agent view"
        sleep 1
        screen=$(tmux capture-pane -p -t "$target" 2>/dev/null | tail -12 | tr '\n' ' ' || true)
        # Confirm that the parent accepts input before proceeding.
        [[ "$screen" != *"This sub-agent is controlled by its parent"* ]] \
            || die "Codex still shows a sub-agent with direct input disabled"
    fi
    local prompt
    # Skip prompt handling for a launch with an empty queue.
    if [ "${#RESUME_PROMPTS[@]}" -gt 0 ]; then
        # Submit each prompt before starting the next one.
        for prompt in "${RESUME_PROMPTS[@]}"; do
            type_codex_prompt "$target" "$prompt"
            case "$prompt" in
                '/goal clear'|'/goal resume'|'/goal pause'|'/goal '*) confirm_codex_goal "$prompt" ;;
            esac
        done
    fi
    # Resume the goal once after delivery unless disabled.
    if $RESUME_GOAL; then
        # Stop if tmux could not type the goal command.
        tmux send-keys -t "$target" -l "/goal resume" || die "cannot type the Codex goal command"
        sleep 2
        # Require confirmation that the goal command left the draft.
        submit_codex_draft "$target" '/goal resume' || die "Codex goal command remains in the draft"
        confirm_codex_goal '/goal resume'
        echo "Codex goal resume submitted."
    fi
    echo "Codex prompt delivered."
}

type_codex_prompt() {
    local target=$1 RESUME_TEXT=$2
    # A previous prompt's notification prefix must not suppress this prompt.
    local tries screen="" marker evidence
    CODEX_HAS_DRAFT=false
    # Avoid waiting for a draft when there is no text to send.
    if [ -n "$RESUME_TEXT" ]; then
        RESUME_TEXT=$(printf '%s\n' "$RESUME_TEXT" | sed -E 's/ Run folder: `[^`]*`\.//')
        # Stop if the current draft cannot be checked safely.
        wait_for_codex_draft "$target" || die "cannot wait for the Codex draft"
    fi
    # Removing the run folder can leave no text to submit.
    if [ -n "$RESUME_TEXT" ]; then
        # Recheck an empty draft in case the user started typing.
        if ! $CODEX_HAS_DRAFT; then
            # Stop if the second draft check fails.
            wait_for_codex_draft "$target" || die "cannot wait for the Codex draft"
        fi
        # Give notifications a visible prefix before typing the body.
        if [[ "$RESUME_TEXT" == '#:'* ]]; then
            RESUME_TEXT=${RESUME_TEXT:2}
            RESUME_TEXT=${RESUME_TEXT# }
            while :; do
                scan_codex_dialogs "$target"
                # Stop if the prefix cannot be typed.
                tmux send-keys -t "$target" -l ' #: auto notify; ' \
                    || die "cannot type the Codex notification prefix"
                # Allow time for the terminal to render the prefix.
                for ((tries=0; tries<10; tries++)); do
                    sleep 0.2
                    scan_codex_dialogs "$target"
                    screen=$(codex_draft "$target")
                    # Start the delay only once the prefix appears.
                    if [[ "$screen" == *'#: auto notify;'* ]]; then
                        break
                    fi
                done
                # Retry an unseen prefix before sending any body text.
                if [ "$tries" -ge 10 ]; then
                    echo "Codex notification prefix was removed or not visible in $target; waiting to retry."
                    # Wait for a late prefix to clear before retrying.
                    wait_for_notification_removal "$target" || die "cannot wait for the Codex draft"
                    continue
                fi
                sleep 5
                scan_codex_dialogs "$target"
                # Record the delay only when timing output is requested.
                if [ -n "${CODEX_DRAFT_WAIT_LOG:-}" ]; then
                    printf '5\n' >> "$CODEX_DRAFT_WAIT_LOG"
                fi
                screen=$(codex_draft "$target")
                # A removed prefix postpones delivery until the next attempt.
                if [[ "$screen" == *'#: auto notify;'* ]]; then
                    # Finish the retry loop only when the entire body was typed.
                    if type_codex_notification "$target" "$RESUME_TEXT"; then
                        break
                    fi
                    # Retry once the partial notification disappears.
                    wait_for_notification_removal "$target" || die "cannot wait for the Codex draft"
                    continue
                fi
                echo "Codex notification prefix was removed from $target; waiting to retry."
                # Allow time for typing after the user removes the prefix.
                wait_for_codex_draft "$target" true || die "cannot wait for the Codex draft"
            done
        # Separate appended text from the user's last word.
        elif $CODEX_HAS_DRAFT; then
            RESUME_TEXT=" $RESUME_TEXT"
        fi
        # Skip direct typing when the notification body was sent in chunks.
        if [[ "$screen" != *'#: auto notify;'* ]]; then
            # Stop before Enter if typing the prompt failed.
            tmux send-keys -t "$target" -l "$RESUME_TEXT" || die "cannot type the Codex prompt"
        fi
        marker=$(printf '%s\n' "$RESUME_TEXT" | awk 'NF { line=$0 } END { print line }' | tail -c 36 | tr -d '[:space:]')
        # Bound the wait for the end of the prompt to appear.
        for ((tries=0; tries<30; tries++)); do
            scan_codex_dialogs "$target"
            screen=$(codex_draft "$target" | tr -d '[:space:]')
            # Check near the cursor when the draft boundaries are hidden.
            [ -n "$screen" ] || screen=$(codex_cursor_area "$target")
            # The final marker indicates that the prompt has rendered.
            if [[ "$screen" == *"$marker"* ]]; then
                break
            fi
            sleep 1
        done
        # Avoid submitting a partial prompt after the wait expires.
        [ "$tries" -lt 30 ] || die "Codex notification did not appear in the draft"
        sleep 2
        case "$RESUME_TEXT" in
            # Slash commands can finish without a transcript entry.
            /*) submit_codex_draft "$target" "$marker" || die "Codex command was not confirmed" ;;
            # Use transcript evidence for ordinary prompts.
            *)
                evidence=$(printf '%s\n' "$RESUME_TEXT" | awk '/^Output: / {sub(/^Output: /, ""); gsub(/`/, ""); sub(/\.$/, ""); print; exit}')
                # Use the prompt itself when it has no output path.
                [ -n "$evidence" ] || evidence=$RESUME_TEXT
                # Stop the queue if submission cannot be confirmed.
                submit_codex_draft "$target" "$marker" "$evidence" || die "Codex prompt was not confirmed"
                ;;
        esac
    fi
}
