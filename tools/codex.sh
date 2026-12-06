#!/usr/bin/env bash
# codex.sh -- runs a job detached and sends its result to Codex through `launch.sh`.
#
# Usage:
#   codex.sh --path=<program> [--pwd=<dir>] [--log=<file>]
#            [--find=<tmux-session>] [--session-id=<id>] [--no-goal] [--duration=<seconds>]
#            [--codex-option=<option>]...
#            [-- <argument>...]
#   codex.sh --help
#
#   --path=<program>       The program to run, with arguments after `--`.
#                          A non-executable .sh file is run with /bin/bash.
#   --pwd=<dir>            The job directory, defaulting to the current directory.
#   --log=<file>           The job output file, defaulting to the run folder.
#   --find=<tmux-session>  The tmux session to reuse or create.
#   --session-id=<id>      The Codex session to notify or resume.
#   --no-goal              Do not resume the Codex goal.
#   --duration=<seconds>   Interval between health notifications (default: 900).
#   --codex-option=<opt>   An option for `codex resume`, when a restart is needed.
#   --help                 Print this usage.

set -uo pipefail

PROGRAM=""
JOB_DIR=$PWD
SESSION_DIR=$PWD
LOG_FILE=""
FIND_ID=""
SESSION_ID=${CODEX_THREAD_ID:-${CODEX_SESSION_ID:-}}
STATE_DIR=""
ENVIRONMENT_FILE=""
WORKER=false
RESUME_GOAL=true
DURATION=900
CODEX_OPTIONS=()
STATE_ROOT=${XDG_CACHE_HOME:-$HOME/.cache}/codex-tasks

print_usage() {
    sed -n '2,/^$/{s/^# \{0,1\}//;p}' "$0"
}

die() {
    echo "codex.sh: $*" >&2
    exit 1
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --path=*) PROGRAM=${1#--path=} ;;
        --pwd=*) JOB_DIR=${1#--pwd=} ;;
        --log=*) LOG_FILE=${1#--log=} ;;
        --id=*) FIND_ID=${1#--id=} ;;
        --find=*) FIND_ID=${1#--find=} ;;
        --find) FIND_ID=${2:-}; shift ;;
        --session-id=*) SESSION_ID=${1#--session-id=} ;;
        --no-goal) RESUME_GOAL=false ;;
        --duration=*) DURATION=${1#--duration=} ;;
        --codex-option=*) CODEX_OPTIONS+=("${1#--codex-option=}") ;;
        --pane=*|--pane-process=*|--pane-start=*) ;;
        --session-dir=*) SESSION_DIR=${1#--session-dir=} ;;
        --state-dir=*) STATE_DIR=${1#--state-dir=} ;;
        --environment-file=*) ENVIRONMENT_FILE=${1#--environment-file=} ;;
        --worker) WORKER=true ;;
        --) shift; break ;;
        -h|--help) print_usage; exit 0 ;;
        *) print_usage >&2; die "unknown option: $1" ;;
    esac
    shift
done

[ -n "$PROGRAM" ] || die "--path=<program> is required"
[ -d "$JOB_DIR" ] || die "no such folder for --pwd: $JOB_DIR"
[[ "$DURATION" =~ ^[0-9]+$ ]] && [ "$DURATION" -gt 0 ] \
    || die "--duration must be a positive number of seconds"

if $WORKER; then
    if [ -n "$ENVIRONMENT_FILE" ]; then
        [ -r "$ENVIRONMENT_FILE" ] || die "worker environment is missing"
        . "$ENVIRONMENT_FILE"
        rm -f -- "$ENVIRONMENT_FILE" \
            || die "cannot remove the worker environment"
    fi
    [ -n "$STATE_DIR" ] && [ -n "$LOG_FILE" ] || die "worker state is missing"
    run_command=("$PROGRAM" "$@")
    script_path=$PROGRAM
    case "$script_path" in /*) ;; *) script_path="$JOB_DIR/$script_path" ;; esac
    if [[ "$PROGRAM" == *.sh ]] && [ -f "$script_path" ] \
        && [ ! -x "$script_path" ]; then
        run_command=(/bin/bash "$PROGRAM" "$@")
    fi
    case "${PROGRAM##*/}" in
        bash|sh)
            if [ "$#" -gt 0 ]; then
                display_args=("$@")
                if [ "$1" = -c ] && [ "$#" -gt 1 ]; then
                    display_args=("${display_args[@]:1}")
                fi
                printf -v display_command '%s ' "${display_args[@]}"
                display_command=${display_command% }
                display_command=${display_command//$'\n'/ }
            else
                display_command=${PROGRAM##*/}
            fi ;;
        *) display_command=$PROGRAM ;;
    esac
    echo "$$" > "$STATE_DIR/runner.pid"
    start=$(date +%s)
    export CODEX_DRAFT_WAIT_LOG="$STATE_DIR/draft-wait-seconds"
    (
        if cd "$JOB_DIR"; then
            {
                printf 'PWD: %s\nCommand: ' "$PWD"
                printf '%q ' "${run_command[@]}"
                printf '\n'
            } >> "$LOG_FILE"
            "${run_command[@]}" >> "$LOG_FILE" 2>&1
            status=$?
        else
            printf 'Cannot enter job directory: %s\n' "$JOB_DIR" >> "$LOG_FILE"
            status=1
        fi
        date +%s > "$STATE_DIR/job.finished"
        printf '%s\n' "$status" > "$STATE_DIR/job.status"
    ) &
    job_pid=$!
    printf '%s\n' "$job_pid" > "$STATE_DIR/job.pid"
    next_check=$((start + DURATION))
    cd "$SESSION_DIR" || cd "$STATE_DIR" \
        || die "cannot enter the session or run directory"
    while [ ! -f "$STATE_DIR/job.status" ]; do
        now=$(date +%s)
        if [ "$now" -ge "$next_check" ]; then
            if [ -f "$STATE_DIR/job.status" ]; then
                break
            fi
            {
                printf '#: Check health of: `%s` (running for %s seconds).\n' \
                    "$display_command" "$((now - start))"
                printf 'Output: `%s`.\n' "$LOG_FILE"
            } > "$STATE_DIR/health-prompt.txt"
            "$STATE_DIR/notifier/launch.sh" --agent=codex --no-goal \
                --find "$FIND_ID" --resume "$SESSION_ID" \
                --prompt-file "$STATE_DIR/health-prompt.txt" -- "${CODEX_OPTIONS[@]}" < /dev/null \
                || echo "codex.sh: health notification failed" >&2
            next_check=$(( $(date +%s) + DURATION ))
        else
            sleep 1
        fi
    done
    wait "$job_pid" || true
    status=$(cat "$STATE_DIR/job.status")
    elapsed=$(( $(cat "$STATE_DIR/job.finished") - start ))
    {
        printf '#: codex.sh ran: `%s`.\n' "$display_command"
        printf 'Output: `%s`.\n' "$LOG_FILE"
        if [ "$status" -eq 0 ]; then
            printf 'Result was success (exit 0) after %s seconds.\n' \
                "$elapsed"
        else
            printf 'Result was failure (exit %s) after %s seconds.\n' \
                "$status" "$elapsed"
        fi
    } > "$STATE_DIR/prompt.txt"
    cd "$SESSION_DIR" || cd "$STATE_DIR" \
        || die "cannot enter the session or run directory"
    goal_args=()
    if ! $RESUME_GOAL; then
        goal_args+=(--no-goal)
    fi
    "$STATE_DIR/notifier/launch.sh" --agent=codex "${goal_args[@]}" \
        --find "$FIND_ID" --resume "$SESSION_ID" \
        --prompt-file "$STATE_DIR/prompt.txt" -- "${CODEX_OPTIONS[@]}" < /dev/null
    notify_status=$?
    printf '%s\n' "$notify_status" > "$STATE_DIR/notification.status"
    if [ "$notify_status" -ne 0 ]; then
        echo "codex.sh: notification failed (exit $notify_status); result: $STATE_DIR/prompt.txt" >&2
        tmux display-message -t "$FIND_ID:" -d 15000 "codex.sh notification failed; see $STATE_DIR/runner.log" 2>/dev/null || true
        exit "$notify_status"
    fi
    exit "$status"
fi

command -v tmux >/dev/null || die "needs tmux"
if [ -z "$FIND_ID" ]; then
    [ -n "${TMUX:-}" ] \
        || die "--find=<tmux-session> is required outside tmux"
    if [ -n "$SESSION_ID" ]; then
        FIND_ID=$(tmux list-panes -a -F '#{pane_pid} #{session_name}' | while read -r pane_pid session_name; do
            foreground=$(ps -o tpgid= -p "$pane_pid" 2>/dev/null | tr -d ' ')
            if [ -n "$foreground" ] && ps -o args= -p "$foreground" 2>/dev/null | grep -Fq -- "$SESSION_ID"; then
                printf '%s\n' "$session_name"
                break
            fi
        done)
    fi
    if [ -z "$FIND_ID" ] && [ -n "${TMUX_PANE:-}" ]; then
        FIND_ID=$(tmux display-message -p -t "$TMUX_PANE" '#{session_name}' 2>/dev/null || true)
    fi
    [ -n "$FIND_ID" ] || FIND_ID=$(tmux display-message -p '#{session_name}' 2>/dev/null) \
        || die "cannot find the tmux session"
fi
: "${SESSION_ID:=$FIND_ID}"
if $RESUME_GOAL; then
    goal_status=$(python3 - "$SESSION_ID" <<'PYGOAL'
import os, sqlite3, sys
path = os.path.join(os.path.expanduser(os.environ.get('CODEX_HOME', '~/.codex')), 'goals_1.sqlite')
try:
    db = sqlite3.connect('file:' + path + '?mode=ro', uri=True)
    row = db.execute('SELECT status FROM thread_goals WHERE thread_id = ?', (sys.argv[1],)).fetchone()
    print(row[0] if row else '')
except sqlite3.Error:
    print('')
PYGOAL
)
    if [ "$goal_status" != active ]; then
        RESUME_GOAL=false
    fi
fi
JOB_DIR=$(cd "$JOB_DIR" && pwd -P) || die "cannot resolve the job directory"
mkdir -p "$STATE_ROOT" || die "cannot create $STATE_ROOT"
STATE_DIR=$(umask 077; mktemp -d "$STATE_ROOT/$(printf '%s' "$FIND_ID" | tr '/.:' '___')-XXXXXXXX") \
    || die "cannot create the run folder"
if [ -z "$LOG_FILE" ]; then
    LOG_FILE="$STATE_DIR/output.log"
elif [[ "$LOG_FILE" != /* ]]; then
    LOG_FILE="$JOB_DIR/$LOG_FILE"
fi
(umask 077; touch "$LOG_FILE") || die "cannot write $LOG_FILE"
chmod 600 "$LOG_FILE" || die "cannot protect $LOG_FILE"
source_dir=$(dirname "$(readlink -f "$0")")
notifier_dir="$STATE_DIR/notifier"
mkdir -p "$notifier_dir/lib" "$notifier_dir/shell-libs" "$notifier_dir/codex-parent-session" \
    || die "cannot create the notifier snapshot"
cp -p "$source_dir/launch.sh" "$notifier_dir/launch.sh" \
    && cp -p "$source_dir/lib/claude-session.sh" "$notifier_dir/lib/claude-session.sh" \
    && cp -p "$source_dir/shell-libs/launch-codex.sh" "$notifier_dir/shell-libs/launch-codex.sh" \
    && cp -p "$source_dir/codex-parent-session/"* "$notifier_dir/codex-parent-session/" \
    || die "cannot save the notifier snapshot"
ENVIRONMENT_FILE="$STATE_DIR/environment.sh"
(umask 077; export -p > "$ENVIRONMENT_FILE") \
    || die "cannot save the worker environment"
option_args=()
if ! $RESUME_GOAL; then
    option_args+=(--no-goal)
fi
for option in "${CODEX_OPTIONS[@]}"; do
    option_args+=("--codex-option=$option")
done
printf -v worker_command '%q ' "$(readlink -f "$0")" --worker --path="$PROGRAM" \
    --pwd="$JOB_DIR" --log="$LOG_FILE" --find="$FIND_ID" --session-id="$SESSION_ID" \
    --duration="$DURATION" \
    --session-dir="$SESSION_DIR" --state-dir="$STATE_DIR" --environment-file="$ENVIRONMENT_FILE" \
    "${option_args[@]}" -- "$@"
printf -v runner_log '%q' "$STATE_DIR/runner.log"
tmux run-shell -b "${worker_command}> $runner_log 2>&1 < /dev/null; exit 0" \
    || die "cannot start the task"
echo "Task started. Output: $LOG_FILE. Run folder: $STATE_DIR."
