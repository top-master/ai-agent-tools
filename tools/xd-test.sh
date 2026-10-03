#!/usr/bin/env bash
#
# xd-test.sh -- run a test executable and prefix every output line with the Unix
# time in MILLISECONDS and an OUT/ERR tag, so a test's stdout and stderr can be
# read on one timeline. This is what turns a run into a profiling trace when
# hunting a timing bug: e.g. correlate QtTest's PASS/FAIL (stdout -> OUT) with a
# library's qDebug trace (stderr -> ERR), and a stall shows up as a gap between
# consecutive millisecond stamps.
#
# Usage:
#   xd-test.sh --run=/path/to/test-executable [args passed through to it ...]
#
# Every emitted line looks like:
#   1789839297312 ERR [QSocks5] _q_controlSocketReadNotification ...
#   1789839297314 OUT PASS   : tst_QFtp::connectToHost(...)
#
# General purpose: it does nothing test-framework-specific. The CALLER sets any
# environment the executable needs (LD_LIBRARY_PATH, QT_QPA_PLATFORM, ...) and
# passes framework arguments (test function names, -nocrashhandler, ...) after
# --run. All tagged output goes to this script's stdout, so it can be piped or
# redirected as one stream and later sorted by the leading millisecond stamp.
set -uo pipefail

run=""
args=()
for a in "$@"; do
    case "$a" in
        --run=*) run="${a#--run=}" ;;
        --)      ;;                    # tolerate a bare "--" separator
        *)       args+=("$a") ;;
    esac
done

if [ -z "$run" ]; then
    printf 'usage: xd-test.sh --run=/path/to/test-executable [args...]\n' >&2
    exit 2
fi
if [ ! -x "$run" ]; then
    printf 'xd-test.sh: not an executable: %s\n' "$run" >&2
    exit 2
fi

# Per-line stamper: prepend "<unix-ms> <TAG> " to each line it reads. Prefer perl
# (one long-lived process; millisecond clock via Time::HiRes; line-buffered so
# lines appear as they happen), and fall back to a bash read-loop calling date
# when perl is unavailable.
stamp() {
    local tag="$1"
    if command -v perl >/dev/null 2>&1; then
        TAG="$tag" perl -MTime::HiRes=time -ne 'BEGIN { $| = 1 } printf "%d %s %s", time * 1000, $ENV{TAG}, $_'
    else
        local line
        while IFS= read -r line; do
            printf '%s %s %s\n' "$(date +%s%3N)" "$tag" "$line"
        done
    fi
}

# Save this script's real stdout on fd 9 BEFORE any redirection, and point both
# stampers at it explicitly (>&9). Without this the two process substitutions
# inherit fd 1 as bash rewrites it left-to-right: the ERR stamper spawned during
# "2> >(...)" would inherit the stdout already redirected into the OUT stamper's
# pipe, so ERR lines would get re-stamped by OUT. Writing to fd 9 keeps each
# stamper aimed at the caller's original stdout regardless of ordering; lines are
# short and go to one destination, so a stable sort on the first field recovers
# the interleaved OUT/ERR order.
exec 9>&1
"$run" "${args[@]}" > >(stamp OUT >&9) 2> >(stamp ERR >&9)
rc=$?

# The OUT/ERR stampers are process substitutions, not job-control jobs; give them
# a chance to drain before we exit so no trailing lines are lost.
wait 2>/dev/null

exit "$rc"
