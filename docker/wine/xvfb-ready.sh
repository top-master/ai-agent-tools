#!/bin/bash
# Wake xvfb-run if Xvfb has opened its display socket but its signal was lost.
set -u

xvfb-run -a "$@" &
launcher=$!
(
    while kill -0 "$launcher" 2>/dev/null; do
        children=$(cat "/proc/$launcher/task/$launcher/children" 2>/dev/null || true)
        set -- $children
        if [ "$#" -eq 1 ] && [ -r "/proc/$1/cmdline" ]; then
            mapfile -d '' -t command < "/proc/$1/cmdline"
            executable=${command[0]:-}
            if [ "${executable##*/}" = Xvfb ]; then
                display=${command[1]:-}
                display=${display#:}
                if [[ "$display" =~ ^[0-9]+$ ]] && [ -S "/tmp/.X11-unix/X$display" ]; then
                    sleep 1
                    children=$(cat "/proc/$launcher/task/$launcher/children" 2>/dev/null || true)
                    if [ "$children" = "$1 " ] || [ "$children" = "$1" ]; then
                        kill -USR1 "$launcher" 2>/dev/null || true
                    fi
                    exit
                fi
            fi
        fi
        sleep 1
    done
) &
watcher=$!
wait "$launcher"
status=$?
kill "$watcher" 2>/dev/null || true
wait "$watcher" 2>/dev/null || true
exit "$status"
