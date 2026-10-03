#!/bin/sh
# debug-xd.sh -- interactive debug console for run-xd.sh (its sibling).
#
# run-xd.sh builds/tests XD or a --project under wine; when it sees --debug or
# --view= it hands the whole invocation here (this script owns the console logic,
# keeping run-xd.sh lean). This script then calls BACK into run-xd.sh for the
# heavy lifting -- the build and the wine runtime setup -- via run-xd's
# XD_DEBUG_CMD hook, which runs a debugger over the target in the exact
# WINEPREFIX/WINEPATH/Xvfb env `make check` would use.
#
# Usage:
#   debug-xd.sh --debug[=<rel.pro>] [--view=mixed|logs|debug] [--batch[=<cmds>]] \
#               --project <pro> [--test [sub]] [any other run-xd.sh flags]
#
#   --debug[=<rel.pro>]  Open the debug console. The optional value is the .pro to
#                        debug, RELATIVE to the --project dir. It is optional
#                        because --test already names a target; when omitted the
#                        target is --test's (if given) else --project's own .pro.
#   --view=<mode>        Start in this view (default mixed):
#                          mixed  -- build/script logs AND the debug console I/O
#                          logs   -- only run-xd's normal build/script logs
#                          debug  -- only the debug-console (debugger) logs
#                        In the live console, Tab cycles mixed -> logs -> debug.
#   --batch[=<cmds>]     Non-interactive: run the debugger, print its output, exit
#                        (no tmux, no input). Handy for agents/CI. <cmds> is a
#                        newline (or ';')-separated winedbg script; the default
#                        catches a HANG -- it runs the target, waits DBG_WAIT
#                        seconds, breaks in, and dumps `info thread` + `bt all`.
#   Any other flags (--project, --test, --no-docker, --gcc, ...) pass through to
#   run-xd.sh unchanged.
#
# Env knobs: DBG_WAIT (seconds before the batch break-in; default 12),
#            DEBUG_XD_DIR (log/fifo scratch dir; default <build>/.debug-xd or /tmp).

set -u
SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
RUN_XD="$SCRIPT_DIR/run-xd.sh"
[ -x "$RUN_XD" ] || { echo "debug-xd.sh: run-xd.sh not found beside me ($RUN_XD)" >&2; exit 1; }

# ---- parse: pull out our own flags, keep the rest for run-xd.sh --------------
view=mixed
batch=0
batch_cmds=
attach=0            # --attach: run under PLAIN wine (real timing), then attach
                    # winedbg to the hung process -- avoids winedbg perturbing the
                    # app (some hangs only reproduce under unmodified wine).
exe_args=           # --exe-args=<...>: passed to the target exe under winedbg
debug_pro=          # value of --debug=<rel.pro> (may stay empty)
project=            # --project <pro> (also forwarded)
have_test=0
passthru=          # rebuilt run-xd.sh argv (everything except our private flags)
NL='
'
add() { passthru="${passthru:+$passthru$NL}$1"; }   # append one argv item (NL-joined)

while [ $# -gt 0 ]; do
    case "$1" in
        --debug)       : ;;                       # console on, target from --test/--project
        --debug=*)     debug_pro=${1#*=} ;;
        --view=*)      view=${1#*=} ;;
        --batch)       batch=1 ;;
        --batch=*)     batch=1; batch_cmds=${1#*=} ;;
        --attach)      attach=1; batch=1 ;;
        --exe-args=*)  exe_args=${1#*=} ;;
        --project)     shift; project=${1:-}; add --project; add "$project" ;;
        --project=*)   project=${1#*=}; add "$1" ;;
        --test)        have_test=1; add --test
                       case "${2:-}" in ''|-*) : ;; *) add "$2"; shift ;; esac ;;
        --test=*|--test-only|--test-all) have_test=1; add "$1" ;;
        *)             add "$1" ;;
    esac
    shift
done

case "$view" in mixed|logs|debug) : ;; *)
    echo "debug-xd.sh: --view must be mixed|logs|debug (got '$view')" >&2; exit 2 ;;
esac
[ -n "$project" ] || { echo "debug-xd.sh: --project <pro> is required" >&2; exit 2; }

# A debug run is always a test-style run (that is how run-xd builds AND stands up
# the wine env + resolves the target exe). Add --test if the user did not.
[ "$have_test" -eq 1 ] || add --test

# ---- resolve the target .pro (informational; the run-xd hook finds the exe) ---
proj_dir=$(cd "$(dirname -- "$project")" 2>/dev/null && pwd)
if [ -n "$debug_pro" ]; then
    target_pro="$proj_dir/$debug_pro"
    [ -f "$target_pro" ] || echo "debug-xd.sh: note: $target_pro not found (continuing; the build resolves the exe)" >&2
fi

# ---- scratch dir + logs ------------------------------------------------------
DBG=${DEBUG_XD_DIR:-}
if [ -z "$DBG" ]; then
    _pb=$(dirname "$proj_dir")/build/$(basename "$proj_dir")
    [ -d "$_pb" ] && DBG="$_pb/.debug-xd" || DBG="${TMPDIR:-/tmp}/debug-xd.$$"
fi
mkdir -p "$DBG"
# It belongs to the invoking user, also under sudo (see wine.md).
if [ "$(id -u)" -eq 0 ] && [ -n "${SUDO_UID:-}" ]; then
    chown "$SUDO_UID:${SUDO_GID:-$SUDO_UID}" "$DBG"
fi
SCRIPT_LOG="$DBG/script.log"   # run-xd's normal build/test output
DEBUG_LOG="$DBG/debug.log"     # the debugger session (its output + our input echo)
MIXED_LOG="$DBG/mixed.log"     # both, interleaved (the default view)
: > "$SCRIPT_LOG"; : > "$DEBUG_LOG"; : > "$MIXED_LOG"

# ---- the in-container debugger driver (run by run-xd's XD_DEBUG_CMD hook) -----
# It runs there with $DEBUG_EXE (the resolved target .exe) and the wine env set.
# Batch: run the target, wait, break in (SIGINT == Ctrl-C to winedbg), dump
# threads + backtraces -- the shape a HANG needs. Interactive: hand the target to
# winedbg on the shared stdin so the console drives it live.
: "${DBG_WAIT:=12}"
if [ "$attach" -eq 1 ]; then
    [ -n "$batch_cmds" ] || batch_cmds="info thread${NL}bt all"
    CMDS="$DBG/wdbg.cmds"; printf '%s\n' "$batch_cmds" | tr ';' '\n' > "$CMDS"
    # Run under PLAIN wine (unperturbed timing -> reproduces the real hang), wait,
    # then attach winedbg by the app'"'"'s Windows pid (from `info process`) and dump.
    XD_DEBUG_CMD='
      set -u
      exe="$DEBUG_EXE"
      [ -f "$exe" ] || { echo "debug: target exe not found: $exe" >&2; exit 1; }
      echo "debug: running under plain wine (attach after '"$DBG_WAIT"'s): $exe"
      wine "$exe" '"$exe_args"' > "$HOME/.app.out" 2>&1 &
      sleep '"$DBG_WAIT"'
      base=$(basename "$exe")
      # The app is the process whose IMAGE is $base -- NOT start.exe/conhost.exe,
      # which merely carry it on their command line.
      proclist=$(printf "info process\nquit\n" | winedbg 2>/dev/null)
      winpid=$(printf "%s\n" "$proclist" | awk -v b="$base" \
          "index(\$0,b) && \$0 !~ /start\\.exe|conhost|winedbg/ {print \$1; exit}")
      echo "debug: app Windows pid = ${winpid:-<not found>}"
      echo "--- info process ---"; printf "%s\n" "$proclist" | grep -iE "$base|start.exe|conhost" | head
      if [ -n "$winpid" ]; then
          # winedbg treats a bare pid arg as a program to LAUNCH; use its explicit
          # `attach 0x<pid>` command instead (start winedbg with no target).
          { echo "attach 0x$winpid"; cat "'"$CMDS"'"; echo detach; echo quit; } | winedbg 2>&1
      fi
      echo "=== app stdout (tail) ==="; tail -30 "$HOME/.app.out" 2>/dev/null
    '
elif [ "$batch" -eq 1 ]; then
    [ -n "$batch_cmds" ] || batch_cmds="info thread${NL}bt all"
    # winedbg command script (';' or newline separated) in the mounted scratch
    # dir, so the container reads it at the same path.
    CMDS="$DBG/wdbg.cmds"
    printf '%s\n' "$batch_cmds" | tr ';' '\n' > "$CMDS"
    XD_DEBUG_CMD='
      set -u
      exe="$DEBUG_EXE"
      [ -f "$exe" ] || { echo "debug: target exe not found: $exe" >&2; exit 1; }
      fifo="$HOME/.wdbg.$$"; mkfifo "$fifo" 2>/dev/null
      echo "debug: launching under winedbg: $exe"
      winedbg "$exe" '"$exe_args"' < "$fifo" 2>&1 &
      wd=$!
      exec 3>"$fifo"                         # hold the command fifo open
      sleep 2; echo cont >&3                 # run past winedbg'"'"'s entry breakpoint
      sleep '"$DBG_WAIT"'                     # let it reach (and hang in) its work
      echo "debug: breaking in after '"$DBG_WAIT"'s ..."
      kill -INT "$wd" 2>/dev/null            # Ctrl-C -> winedbg prompt
      sleep 2
      cat "'"$CMDS"'" >&3                     # feed the winedbg commands
      echo quit >&3
      wait "$wd" 2>/dev/null
      exec 3>&-; rm -f "$fifo"
    '
else
    # Interactive: winedbg reads the console (container stdin, kept open by -i).
    XD_DEBUG_CMD='
      set -u
      exe="$DEBUG_EXE"
      [ -f "$exe" ] || { echo "debug: target exe not found: $exe" >&2; exit 1; }
      echo "debug: winedbg $exe  (Ctrl-C breaks in; type winedbg commands, e.g. \"info thread\", \"bt all\", \"cont\", \"quit\")"
      exec winedbg "$exe" '"$exe_args"'
    '
fi
export XD_DEBUG_CMD
# A specific --debug=<rel.pro> selects that project's exe (e.g. the app) instead
# of the test runner; run-xd.sh stages it for the hook.
[ -n "$debug_pro" ] && export XD_DEBUG_PRO="$debug_pro"

# ---- runner: run-xd.sh with our passthru argv --------------------------------
run_xd() {
    # shellcheck disable=SC2086  # $passthru is NL-delimited; re-split intentionally
    _OIFS=$IFS; IFS=$NL; set -f; set -- $passthru; set +f; IFS=$_OIFS
    "$RUN_XD" "$@"
}

# =============================================================================
# BATCH: no console, just stream everything and split build-vs-debug by marker.
# =============================================================================
if [ "$batch" -eq 1 ]; then
    echo "debug-xd.sh: batch debug of ${target_pro:-$project} (wait ${DBG_WAIT}s, then: $(printf '%s' "$batch_cmds" | tr '\n' ';'))"
    echo "debug-xd.sh: logs -> $DBG/{script,debug,mixed}.log"
    # Everything run-xd prints up to ">> debug target:" is build/script output;
    # everything after is the debugger session. Split into the two logs live.
    run_xd 2>&1 | awk -v s="$SCRIPT_LOG" -v d="$DEBUG_LOG" -v m="$MIXED_LOG" '
        { print >> m; fflush(m) }
        /^>> debug target:/ { indbg=1 }
        { if (indbg) { print >> d; fflush(d) } else { print >> s; fflush(s) } }
        { print }                       # also echo to our stdout
    '
    exit 0
fi

# =============================================================================
# INTERACTIVE: a tmux console -- top pane = the current view's log (Tab cycles
# mixed/logs/debug), bottom pane = an input line feeding winedbg. Both streams
# are logged to files so an agent can read the whole session afterwards too.
# =============================================================================
if ! command -v tmux >/dev/null 2>&1; then
    echo "debug-xd.sh: tmux not found; falling back to --batch." >&2
    exec "$0" --batch ${debug_pro:+--debug="$debug_pro"} --view="$view" \
        $(printf '%s' "$passthru" | tr '\n' ' ')
fi

MODEFILE="$DBG/view.mode"; echo "$view" > "$MODEFILE"
FIFO="$DBG/console.in"; rm -f "$FIFO"; mkfifo "$FIFO"
SESS="debugxd_$$"

# The run-xd debug run: stdin from the console FIFO (so what the input pane types
# reaches winedbg), stdout split into script/debug/mixed exactly as batch does.
DRIVER="$DBG/driver.sh"
cat > "$DRIVER" <<DRV
#!/bin/sh
export XD_DEBUG_CMD='$XD_DEBUG_CMD'
"$RUN_XD" $(printf '%s' "$passthru" | tr '\n' ' ') < "$FIFO" 2>&1 | awk -v s="$SCRIPT_LOG" -v d="$DEBUG_LOG" -v m="$MIXED_LOG" '
    { print >> m; fflush(m); if (i) { print >> d; fflush(d) } else { print >> s; fflush(s) } }
    /^>> debug target:/ { i=1 }
'
echo "[debug-xd: run-xd exited (\$?). Press Enter to close.]" >> "$DEBUG_LOG"
DRV
chmod +x "$DRIVER"

# Top pane: follow whichever log the current mode selects, restarting the tail
# when Tab changes the mode. A tiny header names the mode.
VIEWER="$DBG/viewer.sh"
cat > "$VIEWER" <<VW
#!/bin/sh
last=
while :; do
    m=\$(cat "$MODEFILE" 2>/dev/null); : "\${m:=mixed}"
    case "\$m" in logs) f="$SCRIPT_LOG";; debug) f="$DEBUG_LOG";; *) f="$MIXED_LOG";; esac
    clear
    printf '=== debug-xd view: %s  (Tab: mixed->logs->debug) ===\n' "\$m"
    tail -n 1000 -F "\$f" & tp=\$!
    while [ "\$(cat "$MODEFILE" 2>/dev/null)" = "\$m" ]; do sleep 0.3; done
    kill \$tp 2>/dev/null; wait \$tp 2>/dev/null
done
VW
chmod +x "$VIEWER"

# Input pane: read a line, echo it into the debug log (so it shows in the view),
# and forward it to the console FIFO (-> run-xd -> winedbg stdin).
INPUT="$DBG/input.sh"
cat > "$INPUT" <<IN
#!/bin/sh
exec 3>"$FIFO"
printf '[debug-xd input -- type winedbg commands; Tab (top pane) switches view]\n'
while :; do
    printf 'wdbg> '
    if ! IFS= read -r line; then break; fi
    printf '> %s\n' "\$line" >> "$DEBUG_LOG"
    printf '> %s\n' "\$line" >> "$MIXED_LOG"
    printf '%s\n' "\$line" >&3
done
IN
chmod +x "$INPUT"

# Cycle-mode helper bound to Tab.
CYCLE="$DBG/cycle.sh"
cat > "$CYCLE" <<CY
#!/bin/sh
m=\$(cat "$MODEFILE" 2>/dev/null)
case "\$m" in mixed) n=logs;; logs) n=debug;; *) n=mixed;; esac
echo "\$n" > "$MODEFILE"
CY
chmod +x "$CYCLE"

echo "debug-xd.sh: opening console (view=$view). Logs: $DBG/{script,debug,mixed}.log"
tmux new-session -d -s "$SESS" -x 200 -y 50 "$VIEWER"
tmux split-window -v -t "$SESS" -l 8 "$DRIVER"       # run-xd/debugger driver keeps the session alive
tmux split-window -v -t "$SESS" -l 3 "$INPUT"
tmux select-pane -t "$SESS".2                         # focus the input pane
tmux bind-key -n Tab run-shell "$CYCLE"
tmux set-option -t "$SESS" status off
tmux attach-session -t "$SESS"

echo "debug-xd.sh: console closed. Full transcript in $DBG/mixed.log"
