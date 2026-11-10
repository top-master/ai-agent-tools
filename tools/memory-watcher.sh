#!/usr/bin/env bash
# memory-watcher.sh -- runs a job, and pauses it once RAM use reaches a limit:
# it stops the job's whole process tree, saves the stack of the process using
# the most RAM, then has Claude Code look at it through launch.sh. A job that
# ends on its own hands Claude Code its result the same way.
#
# Usage:
#   memory-watcher.sh --path=<program> --id=<id> [--pwd=<dir>]
#                     [--limit-percent=<n>] [--session-id=<session-id>]
#                     [--claude-option=<option>]... [-- <argument>...]
#   memory-watcher.sh --wait[=<run folder>] [--id=<id>]
#
#   --path=<program>        the job to run, with the arguments after `--`.
#   --pwd=<dir>             the folder the job runs in (default: this one).
#   --limit-percent=<n>     the share of RAM in use, in percent, that pauses
#                           the job (default 95).
#   --id=<id>               launch.sh's --find: the tmux session Claude Code
#                           runs, or is to run, in.
#   --session-id=<id>       launch.sh's --resume: the Claude Code session to
#                           resume (default: the --id value).
#   --claude-option=<opt>   an option `claude` launches with, such as
#                           --dangerously-skip-permissions; give it once per
#                           option.
#   --wait[=<run folder>]   instead of a job, wait for the watcher of that
#                           run folder (else of the newest run of --id) to
#                           end, then print its prompt; run as a Claude Code
#                           background task, it keeps the watcher from
#                           typing that prompt into the session.
#   --help                  print this usage.
#
# It exits with the job's own exit code once the job ends, or with 3 once it
# paused the job; launch.sh runs from the folder memory-watcher.sh was started
# in, the session's project folder. Each prompt starts with "#: ", and ends in
# "Result was, success", "Result was, failure", or "Result was, reaching <n>%
# limit after <m> minutes and <s> seconds".

set -uo pipefail

# Pauses the job once this share of RAM, in percent, is in use.
LIMIT_PERCENT=95

# Names the job; set from --path.
PROGRAM=""

# Lets the job run in its own folder; set from --pwd.
JOB_DIR=$PWD

# Tells launch.sh which tmux session to find, and which session to resume.
FIND_ID=""
SESSION_ID=""

# Options `claude` launches with, handed on to launch.sh after its `--`.
CLAUDE_OPTIONS=()

# Lets each run keep its stack, process tree and prompt files apart.
STATE_DIR=""

# Lets the pause prompt say how long the job ran; set as the job starts.
JOB_START=0

# Picks the waiting mode, and the run folder it waits on (empty for the
# newest run of --id); set from --wait.
WAIT_MODE=false
WAIT_DIR=""

# Holds the run folders of every run, one per watcher.
STATE_ROOT=${XDG_CACHE_HOME:-$HOME/.cache}/memory-watcher

. "$(dirname "$(readlink -f "$0")")/lib/claude-session.sh"

# MARK: Helpers.

# Prints the usage block at the top of this file.
print_usage() {
    sed -n '2,/^$/{s/^# \{0,1\}//;p}' "$0"
}

# Prints the error, then exits with 1.
die() {
    echo "memory-watcher.sh: $*" >&2
    exit 1
}

# Prints the share of RAM in use, in whole percent: what MemAvailable leaves
# out of MemTotal.
memory_used_percent() {
    awk '/^MemTotal:/ { total = $2 } /^MemAvailable:/ { available = $2 }
        END { if (total > 0) printf "%d", (total - available) * 100 / total }' \
        /proc/meminfo
}

# Prints the given process and all of its descendants, parents first.
process_tree() {
    local pid child
    echo "$1"
    for child in $(pgrep -P "$1"); do
        process_tree "$child"
    done
}

# Prints the pid that uses the most RAM (resident set) among the given ones.
largest_process() {
    local pid rss best=0 best_pid=$1
    for pid in "$@"; do
        rss=$(awk '/^VmRSS:/ { print $2 }' "/proc/$pid/status" 2>/dev/null)
        if [ -n "$rss" ] && [ "$rss" -gt "$best" ]; then
            best=$rss
            best_pid=$pid
        fi
    done
    echo "$best_pid"
}

# Prints how long the job has run, as "<m> minutes and <s> seconds".
elapsed_text() {
    local seconds=$(( $(date +%s) - JOB_START ))
    echo "$(( seconds / 60 )) minutes and $(( seconds % 60 )) seconds"
}

# Writes the prompt's base context, the same for every outcome, into the
# prompt file.
write_base_context() {
    {
        echo "#: memory-watcher.sh ran a job: \`$PROGRAM\` in \`$JOB_DIR\` (process tree under pid $JOB_PID, RAM limit ${LIMIT_PERCENT}%)."
        echo "Its run folder is $STATE_DIR; read the job's own logs for what it did."
    } > "$STATE_DIR/prompt.txt"
}

# Prints the start time of the given process (field 22 of its stat file),
# which tells it apart from a later process that reuses its pid.
process_start() {
    sed 's/.*) //' "/proc/$1/stat" 2>/dev/null | awk '{ print $20 }'
}

# Succeeds when the given process is a descendant of the given ancestor.
descends_from() {
    local pid=$1
    while [ -n "$pid" ] && [ "$pid" -gt 1 ]; do
        if [ "$pid" = "$2" ]; then
            return 0
        fi
        pid=$(ps -o ppid= -p "$pid" 2>/dev/null | tr -d ' ')
    done
    return 1
}

# Succeeds while the process that `--wait` registered in the run folder still
# runs as a background task of the Claude Code session `SESSION_ID`: that
# session then gets the result from it, and needs no typed prompt.
session_waits() {
    local pid start claude_pid
    [ -f "$STATE_DIR/waiter" ] || return 1
    read -r pid start < "$STATE_DIR/waiter" || return 1
    [ -n "$pid" ] && [ "$(process_start "$pid")" = "$start" ] || return 1
    claude_pid=$(claude_session_pid "$SESSION_ID") || return 1
    descends_from "$pid" "$claude_pid"
}

# Ends the prompt with its "Result was, ..." line, then hands it to Claude
# Code through launch.sh, unless the session waits on this run already.
hand_to_claude() {
    echo "Result was, $1" >> "$STATE_DIR/prompt.txt"
    if session_waits; then
        return 0
    fi
    "$(dirname "$(readlink -f "$0")")/launch.sh" --find "$FIND_ID" \
        --resume "$SESSION_ID" --prompt-file "$STATE_DIR/prompt.txt" -- "${CLAUDE_OPTIONS[@]}" \
        < /dev/null
}

# MARK: Pause.

# Stops the job's process tree, saves the tree and the largest process's
# stack, then hands both to Claude Code through launch.sh.
pause_job() {
    local percent=$1 tree pid target elapsed
    # Parents stop first, hence none of them forks a new child meanwhile.
    tree=$(process_tree "$JOB_PID")
    for pid in $tree; do
        kill -STOP "$pid" 2>/dev/null
    done
    # shellcheck disable=SC2086  # one pid per word.
    target=$(largest_process $tree)
    # shellcheck disable=SC2086
    ps -o pid,ppid,rss,etime,args -p "$(echo $tree | tr ' ' ',')" > "$STATE_DIR/tree.txt" 2>&1
    # The parent shell of the job execs gdb on the target; it stays an
    # ancestor of the job, which ptrace_scope 1 demands of a tracer.
    echo "$target" > "$STATE_DIR/control"
    for _ in $(seq 1 240); do
        kill -0 "$HOLDER_PID" 2>/dev/null || break
        sleep 0.5
    done
    kill -KILL "$HOLDER_PID" 2>/dev/null
    # gdb may let the target run on as it detaches.
    for pid in $tree; do
        kill -STOP "$pid" 2>/dev/null
    done
    elapsed=$(elapsed_text)
    write_base_context
    {
        echo "It paused the job at ${percent}% RAM in use: the whole process tree is stopped with SIGSTOP."
        echo "The largest process is pid $target ($(tr '\0' ' ' < "/proc/$target/cmdline" 2>/dev/null | cut -c1-200 | sed 's/ *$//'))."
        echo "Its stack is in $STATE_DIR/stack.txt, the process tree with RSS in $STATE_DIR/tree.txt."
        echo "Find out what went wrong, then resume the tree with \`kill -CONT\` on each pid of tree.txt, or end it."
    } >> "$STATE_DIR/prompt.txt"
    hand_to_claude "reaching ${LIMIT_PERCENT}% limit after $elapsed"
    echo "memory-watcher.sh: paused pid $JOB_PID at ${percent}% RAM; see $STATE_DIR."
    exit 3
}

# MARK: Wait.

# Prints the newest run folder of `FIND_ID` whose watcher still runs; waits up
# to 10 seconds for one, as the watcher may still be starting.
newest_live_run() {
    local dir pid
    for _ in $(seq 1 20); do
        for dir in $(ls -td "$STATE_ROOT/$(printf '%s' "$FIND_ID" | tr '/.:' '___')"-*/ 2>/dev/null); do
            pid=$(cat "$dir/watcher.pid" 2>/dev/null)
            if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
                echo "${dir%/}"
                return 0
            fi
        done
        sleep 0.5
    done
    return 1
}

# Registers this process in the run folder, waits for its watcher to end,
# then prints the prompt it wrote and exits with the job's exit code (3 for a
# paused job).
wait_for_watcher() {
    local pid status
    if [ -z "$WAIT_DIR" ]; then
        [ -n "$FIND_ID" ] || die "--wait needs a run folder or --id=<id>"
        WAIT_DIR=$(newest_live_run) || die "no running watcher for --id=$FIND_ID"
    fi
    STATE_DIR=$WAIT_DIR
    pid=$(cat "$STATE_DIR/watcher.pid" 2>/dev/null) \
        || die "no watcher in $STATE_DIR"
    echo "$$ $(process_start "$$")" > "$STATE_DIR/waiter"
    while kill -0 "$pid" 2>/dev/null; do
        sleep 5
    done
    echo "exit=$(cat "$STATE_DIR/job.status" 2>/dev/null || echo paused)"
    cat "$STATE_DIR/prompt.txt" 2>/dev/null
    status=$(cat "$STATE_DIR/job.status" 2>/dev/null || echo 3)
    exit "$status"
}

# MARK: Main.

while [ "$#" -gt 0 ]; do
    case "$1" in
        --path=*) PROGRAM=${1#--path=} ;;
        --pwd=*) JOB_DIR=${1#--pwd=} ;;
        --limit-percent=*) LIMIT_PERCENT=${1#--limit-percent=} ;;
        --id=*) FIND_ID=${1#--id=} ;;
        --session-id=*) SESSION_ID=${1#--session-id=} ;;
        --claude-option=*) CLAUDE_OPTIONS+=("${1#--claude-option=}") ;;
        --wait) WAIT_MODE=true ;;
        --wait=*) WAIT_MODE=true; WAIT_DIR=${1#--wait=} ;;
        --) shift; break ;;
        -h|--help) print_usage; exit 0 ;;
        *) print_usage >&2; die "unknown option: $1" ;;
    esac
    shift
done

if $WAIT_MODE; then
    wait_for_watcher
fi
[ -n "$PROGRAM" ] || die "--path=<program> is required"
[ -n "$FIND_ID" ] || die "--id=<id> is required"
[[ $LIMIT_PERCENT =~ ^[0-9]+$ ]] && [ "$LIMIT_PERCENT" -le 100 ] \
    || die "--limit-percent needs a whole number from 0 to 100: $LIMIT_PERCENT"
[ -d "$JOB_DIR" ] || die "no such folder for --pwd: $JOB_DIR"
: "${SESSION_ID:=$FIND_ID}"

# Kept out of /tmp, which free-memory.sh sweeps.
STATE_DIR=$STATE_ROOT/$(printf '%s' "$FIND_ID" | tr '/.:' '___')-$(date +%Y%m%d-%H%M%S)
mkdir -p "$STATE_DIR" || die "cannot create $STATE_DIR"
mkfifo "$STATE_DIR/control" || die "cannot create $STATE_DIR/control"
# Lets an agent end this watcher and its helper shell together, before the job
# (see memory-watcher.md).
ps -o pgid= -p "$$" | tr -d ' ' > "$STATE_DIR/watcher.pgid"
# Lets `--wait` find this watcher.
echo "$$" > "$STATE_DIR/watcher.pid"

# Starts the job under a parent shell that waits for a target pid on the
# control pipe, then becomes gdb on it (see pause_job).
(
    cd "$JOB_DIR" || exit 1
    # Its own session keeps the stopped job alive once its parents exit,
    # which a stopped process group of theirs would not survive.
    JOB_STATUS="$STATE_DIR/job.status" setsid sh -c \
        '"$@"; echo "$?" > "$JOB_STATUS"' sh "$PROGRAM" "$@" &
    echo "$!" > "$STATE_DIR/job.pid"
    read -r target < "$STATE_DIR/control" || exit 0
    if command -v gdb > /dev/null 2>&1; then
        exec gdb -p "$target" -batch -iex 'set debuginfod enabled off' \
            -iex 'set auto-load no' -ex 'set pagination off' \
            -ex 'thread apply all bt' > "$STATE_DIR/stack.txt" 2>&1
    fi
    exec eu-stack -p "$target" > "$STATE_DIR/stack.txt" 2>&1
) &
HOLDER_PID=$!
JOB_START=$(date +%s)
for _ in $(seq 1 100); do
    [ -s "$STATE_DIR/job.pid" ] && break
    sleep 0.05
done
JOB_PID=$(cat "$STATE_DIR/job.pid" 2>/dev/null)
[ -n "$JOB_PID" ] || die "the job did not start"

while kill -0 "$JOB_PID" 2>/dev/null; do
    percent=$(memory_used_percent)
    if [ "$percent" -ge "$LIMIT_PERCENT" ]; then
        pause_job "$percent"
    fi
    sleep 0.5
done

# The job ended on its own: the parent shell still waits on the pipe.
kill "$HOLDER_PID" 2>/dev/null
rm -f "$STATE_DIR/control"
status=$(cat "$STATE_DIR/job.status" 2>/dev/null || echo 1)
write_base_context
echo "The job ended on its own after $(elapsed_text), with exit code $status." >> "$STATE_DIR/prompt.txt"
if [ "$status" = 0 ]; then
    hand_to_claude "success"
else
    hand_to_claude "failure"
fi
exit "$status"
