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
    local target=$1 screen options mapping key choice attempt
    shift
    set -- "$@" 'Update available=Skip until next version' 'Leave paused=Leave paused' 'Replace current goal=Keep the current goal' '~use.*session.*(dir|folder)=~use.*session.*(dir|folder)'
    for ((attempt=0; attempt<4; attempt++)); do
        screen=$(tmux capture-pane -p -t "$target" 2>/dev/null | tail -24 || true)
        options=$(codex_dialog_options "$target")
        if [ "$(printf '%s\n' "$options" | awk -F '\t' '$1 == 0 || $1 == 1 {n++} END {print n+0}')" -lt 2 ] \
            || ! printf '%s\n' "$options" | awk -F '\t' '$1 == 1 {found=1} END {exit !found}' \
            || { ! printf '%s\n' "$screen" | grep -Eqi 'press enter|enter.*(confirm|continue|select)|esc (to )?(cancel|close|go back|back)' \
                && ! { printf '%s\n' "$options" | grep -Eqi 'leave paused' \
                    && printf '%s\n' "$options" | grep -Eqi 'resume'; }; }; then
            return 0
        fi
        [ "$attempt" -lt 3 ] || die "Codex dialog did not close"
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

submit_codex_draft() {
    local target=$1 marker=$2 evidence=${3:-} attempt screen transcript sent=false
    marker=$(printf '%s' "$marker" | tr -d '[:space:]')
    evidence=$(printf '%s' "$evidence" | tr -d '[:space:]`')
    [ -n "$marker" ] || return 1
    for ((attempt=0; attempt<6; attempt++)); do
        scan_codex_dialogs "$target"
        screen=$(codex_draft "$target" | tr -d '[:space:]')
        if [[ "$screen" != *"$marker"* ]]; then
            if [ -n "$evidence" ]; then
                transcript=$(codex_transcript "$target" | tr -d '[:space:]`')
                [[ "$transcript" == *"$evidence"* ]] && return 0
            elif $sent && tmux capture-pane -p -t "$target" 2>/dev/null \
                    | grep -Eq '^[[:space:]]*›[[:space:]]*Ask Codex to do anything'; then
                return 0
            fi
        fi
        if [ "$attempt" -lt 5 ] && [[ "$screen" == *"$marker"* ]]; then
            tmux send-keys -t "$target" Enter || return 1
            sent=true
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

launch_codex() {
    local target="" command tries screen marker evidence found="" candidate candidate_command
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
            RESUME_TEXT=${RESUME_TEXT:2}
            RESUME_TEXT=${RESUME_TEXT# }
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
                    wait_for_notification_removal "$target" || die "cannot wait for the Codex draft"
                    continue
                fi
                sleep 5
                scan_codex_dialogs "$target"
                if [ -n "${CODEX_DRAFT_WAIT_LOG:-}" ]; then
                    printf '5\n' >> "$CODEX_DRAFT_WAIT_LOG"
                fi
                screen=$(codex_draft "$target")
                if [[ "$screen" == *'#: auto notify;'* ]]; then
                    if type_codex_notification "$target" "$RESUME_TEXT"; then
                        break
                    fi
                    wait_for_notification_removal "$target" || die "cannot wait for the Codex draft"
                    continue
                fi
                echo "Codex notification prefix was removed from $target; waiting to retry."
                wait_for_codex_draft "$target" true || die "cannot wait for the Codex draft"
            done
        elif $CODEX_HAS_DRAFT; then
            RESUME_TEXT=" $RESUME_TEXT"
        fi
        if [[ "$screen" != *'#: auto notify;'* ]]; then
            tmux send-keys -t "$target" -l "$RESUME_TEXT" || die "cannot type the Codex prompt"
        fi
        marker=$(printf '%s\n' "$RESUME_TEXT" | awk 'NF { line=$0 } END { print line }' | tail -c 36 | tr -d '[:space:]')
        for ((tries=0; tries<30; tries++)); do
            scan_codex_dialogs "$target"
            screen=$(codex_draft "$target" | tr -d '[:space:]')
            [ -n "$screen" ] || screen=$(codex_cursor_area "$target")
            if [[ "$screen" == *"$marker"* ]]; then
                break
            fi
            sleep 1
        done
        [ "$tries" -lt 30 ] || die "Codex notification did not appear in the draft"
        sleep 2
        case "$RESUME_TEXT" in
            /*) submit_codex_draft "$target" "$marker" || die "Codex command was not confirmed" ;;
            *)
                evidence=$(printf '%s\n' "$RESUME_TEXT" | awk '/^Output: / {sub(/^Output: /, ""); gsub(/`/, ""); sub(/\.$/, ""); print; exit}')
                [ -n "$evidence" ] || evidence=$RESUME_TEXT
                submit_codex_draft "$target" "$marker" "$evidence" || die "Codex prompt was not confirmed"
                ;;
        esac
    fi
    if $RESUME_GOAL; then
        tmux send-keys -t "$target" -l "/goal resume" || die "cannot type the Codex goal command"
        sleep 2
        submit_codex_draft "$target" '/goal resume' || die "Codex goal command remains in the draft"
        echo "Codex goal resume submitted."
    fi
    echo "Codex prompt delivered."
}

