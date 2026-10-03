#!/usr/bin/env sh
#
# review-session.sh: run a fresh Claude review from a plan file.
#
# A session cannot reliably review its own work in place: asking the same run
# to sit in judgment of itself can trip a false-refusal safeguard. So the
# caller (see review-session.md) writes a plan of what to review, then this
# script hands that plan to a NEW Claude on the review model (Fable). A fresh
# run has no memory of having done the work, so it does not trip that safeguard.
#
# Usage:
#   cd <target-repo-root> && review-session.sh <plan-file-path> [extra-args...]
#
#   <plan-file-path>  full path to the plan the caller wrote, normally a
#                     mktemp file in the system temp folder with a random
#                     suffix so parallel runs never collide.
#   [extra-args...]   optional:
#                       --show     attach to (switch to) the review session at
#                                  once; without it it runs in the BACKGROUND.
#                       --cat      feed the plan by piping it into a headless
#                                  `claude -p`. The DEFAULT instead opens claude
#                                  interactively in the session with the plan as
#                                  its prompt, so its work is visible live.
#                       --no-tmux  run headless in the foreground (this implies
#                                  the piped mode, since there is no window to
#                                  watch or type into).
#                       --resume <id>  resume that session (forked to a new id)
#                                  so the review sees its context.
#                     Any OTHER extra arg is forwarded to the `claude` command.
#
# By default the review runs in a persistent, background tmux session by OPENING
# claude interactively with the plan as its prompt, so you can watch it work;
# pass --show to jump to it. Pass --cat to instead pipe the plan into a headless
# `claude -p` (no live UI). The session is created with plain tmux so it can
# stay in the background; `tmux.sh` (found next to this script, one dir up, on
# PATH, or via $TMUX_SH) is used only to attach with the operator's tmux prefs
# when --show is given, since its own launch mode always attaches.
#
# The review runs in the current directory, so the caller must cd into the
# target repo root first. --dangerously-skip-permissions lets the review edit
# and delete files without asking, so only point it at a repo you can restore
# from git.

set -eu

PLAN="${1:-}"
if [ -z "$PLAN" ] || [ ! -f "$PLAN" ]; then
    echo "review-session.sh: first argument must be an existing plan file" >&2
    echo "  got: '${PLAN}'" >&2
    exit 2
fi
shift

# Options:
#   --show          attach to the review session at once (default: background).
#   --cat           pipe the plan into headless `claude -p` (default: type it
#                   into an interactive claude so the work is visible).
#   --no-tmux       run headless in the foreground instead of a tmux session.
#   --resume <id>   resume that session so the review sees its full context.
# Anything else is forwarded straight to the claude command.
USE_TMUX=1
SHOW=0
CAT_MODE=0
RESUME_ID=""
CLAUDE_EXTRA=""
while [ $# -gt 0 ]; do
    case "$1" in
        --show) SHOW=1 ;;
        --cat) CAT_MODE=1 ;;
        --no-tmux) USE_TMUX=0 ;;
        --resume)
            if [ $# -lt 2 ]; then
                echo "review-session.sh: --resume needs a session id" >&2
                exit 2
            fi
            RESUME_ID="$2"; shift ;;
        --resume=*) RESUME_ID="${1#--resume=}" ;;
        *) CLAUDE_EXTRA="$CLAUDE_EXTRA $1" ;;
    esac
    shift
done

# The model that runs the review. Fable is the review model; override with the
# REVIEW_MODEL environment variable if the id changes.
REVIEW_MODEL="${REVIEW_MODEL:-claude-fable-5}"

# When a session id is given, resume that session so the review sees its full
# context, and fork it to a new id so this second process does not write into
# the original (possibly still-live) session.
RESUME_ARGS=""
if [ -n "$RESUME_ID" ]; then
    RESUME_ARGS=" --resume \"$RESUME_ID\" --fork-session"
fi

# Two ways to invoke claude, both expanded now:
#   CLAUDE_OPEN  interactive (no -p): opens the UI so the review is watchable;
#                the plan gets typed in afterwards.
#   RUN_CAT      headless: the plan is piped into `claude -p`.
CLAUDE_OPEN="claude --dangerously-skip-permissions"
CLAUDE_OPEN="$CLAUDE_OPEN --model \"$REVIEW_MODEL\"$RESUME_ARGS$CLAUDE_EXTRA"
RUN_CAT="cat \"$PLAN\" | $CLAUDE_OPEN -p"

# Foreground or no tmux: there is no window to watch or type into, so run
# headless (piped) regardless of the --cat setting.
if [ "$USE_TMUX" -eq 0 ] || ! command -v tmux >/dev/null 2>&1; then
    if [ "$USE_TMUX" -eq 1 ]; then
        echo "review-session: no tmux found; running in the foreground" >&2
    fi
    exec sh -c "$RUN_CAT"
fi

# Session name tied to the plan's random suffix so parallel runs never clash.
# tmux itself turns '.' and ':' into '_' when creating a session, so do the
# same here, else the later `-t "$SESSION"` targets would miss it.
SESSION="$(basename "$PLAN" .md | tr '.:' '__')"
REPO="$(pwd)"

# Resolve this script's real directory (follow symlinks where possible), so the
# tmux.sh helper can be found next to it or one level up.
SELF="$0"
if command -v readlink >/dev/null 2>&1; then
    RESOLVED="$(readlink -f "$SELF" 2>/dev/null || true)"
    [ -n "$RESOLVED" ] && SELF="$RESOLVED"
fi
SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$SELF")" && pwd -P)"

# Find the operator's tmux.sh helper: $TMUX_SH override, then this script's
# dir, then its parent dir, then PATH.
TMUX_SH="${TMUX_SH:-}"
if [ -z "$TMUX_SH" ]; then
    for cand in "$SCRIPT_DIR/tmux.sh" "$SCRIPT_DIR/../tmux.sh"; do
        if [ -x "$cand" ]; then TMUX_SH="$cand"; break; fi
    done
fi
[ -z "$TMUX_SH" ] && TMUX_SH="$(command -v tmux.sh 2>/dev/null || true)"

# Create the session DETACHED so it stays in the background (tmux.sh --launch
# always attaches, which would yank the user in). The session reads the
# operator's ~/.tmux.conf, so it still gets the shared prefs when attached.
tmux new-session -d -s "$SESSION" -c "$REPO"
sleep 1

if [ "$CAT_MODE" -eq 1 ]; then
    # Piped, headless mode in the pane: feed the plan into claude -p.
    tmux send-keys -t "$SESSION": -l "$RUN_CAT"
    tmux send-keys -t "$SESSION": Enter
else
    # Default: open claude interactively with the plan as its prompt, so its
    # work is visible. The pane's shell expands $(cat PLAN) into one positional
    # argument (no -p), so claude opens the UI and runs the plan on its own,
    # with no fragile paste-and-submit step.
    OPEN_CMD="$CLAUDE_OPEN \"\$(cat \"$PLAN\")\""
    tmux send-keys -t "$SESSION": -l "$OPEN_CMD"
    tmux send-keys -t "$SESSION": Enter

    # A folder claude has never trusted shows a one-time "trust this folder"
    # dialog that would otherwise block the background review. Watch the pane
    # and, if it appears, confirm it once by selecting "Yes, I trust" (option 1)
    # and pressing Enter. The wording may drift, so match it with a loose
    # regexp rather than exact text; stop as soon as claude is clearly running
    # so a trusted folder is not delayed.
    trust_re='yes,? *i trust this folder|no,? *exit|is this a project you'
    ready_re='bypass permissions|esc to interrupt|welcome back|run /init'
    trusted=0
    n=0
    while [ "$n" -lt 30 ]; do
        pane="$(tmux capture-pane -p -t "$SESSION": 2>/dev/null || true)"
        if [ "$trusted" -eq 0 ] && printf '%s' "$pane" | grep -Eqi "$trust_re"; then
            tmux send-keys -t "$SESSION": -l "1"
            tmux send-keys -t "$SESSION": Enter
            trusted=1
        fi
        printf '%s' "$pane" | grep -Eqi "$ready_re" && break
        n=$((n + 1))
        sleep 0.3
    done
fi

if [ "$SHOW" -eq 1 ]; then
    # The user asked to watch it now: attach or switch to the session.
    if [ -n "$TMUX_SH" ] && [ -x "$TMUX_SH" ]; then
        exec "$TMUX_SH" --attach "$SESSION"
    elif [ -n "${TMUX:-}" ]; then
        exec tmux switch-client -t "$SESSION"
    else
        exec tmux attach -t "$SESSION"
    fi
fi

# Background (default): leave the user where they are; say how to reach it.
echo "review-session: running in the background in tmux session '$SESSION'"
echo "  (working dir: $REPO)"
if [ -n "$TMUX_SH" ] && [ -x "$TMUX_SH" ]; then
    echo "  watch it with: $TMUX_SH --attach $SESSION"
else
    echo "  watch it with: tmux attach -t $SESSION"
fi
exit 0
