#!/bin/sh

usage() {
    printf '%s\n' \
        'Usage: filter-logs.sh [--verbose] [--search [--pattern REGEXP]] LOG...' \
        'Write the last 50 lines of each log to a report, or search' \
        'case-insensitively and report 50 lines around each match.' \
        'The default search pattern is error|warning; reports under 100 lines' \
        'are printed, and longer reports are saved at the printed path.'
}

mode=tail
pattern='error|warning'
custom_pattern=0
verbose=0
while [ "$#" -gt 0 ]; do
    case "$1" in
        --search) mode=search; shift ;;
        --verbose) verbose=1; shift ;;
        --pattern)
            if [ "$#" -lt 2 ]; then
                usage >&2
                exit 2
            fi
            pattern=$2
            custom_pattern=1
            shift 2
            ;;
        --help) usage; exit 0 ;;
        --) shift; break ;;
        -*) usage >&2; exit 2 ;;
        *) break ;;
    esac
done
if [ "$#" -eq 0 ] \
    || { [ "$mode" = tail ] && [ "$custom_pattern" -eq 1 ]; }; then
    usage >&2
    exit 2
fi
for log in "$@"; do
    if [ ! -f "$log" ] || [ ! -r "$log" ]; then
        printf 'Cannot read log: %s\n' "$log" >&2
        exit 2
    fi
done
write_report() {
    found=0
    for log in "$@"; do
        if [ "$verbose" -eq 1 ]; then
            printf 'Reading %s\n' "$log" >&3
        fi
        if [ "$mode" = search ]; then
            grep -a -i -q -E -- "$pattern" < "$log"
            result=$?
            if [ "$result" -gt 1 ]; then
                return "$result"
            fi
            if [ "$result" -eq 1 ]; then
                continue
            fi
            printf '==> %s <==\n' "$log"
            grep -a -i -n -E -B 24 -A 25 -- "$pattern" < "$log" || return $?
            found=1
        else
            if [ "$#" -gt 1 ]; then
                printf '==> %s <==\n' "$log"
            fi
            tail -n 50 < "$log" || return $?
        fi
    done
    if [ "$mode" = search ] && [ "$found" -eq 0 ]; then
        return 1
    fi
}
report=$(mktemp "${TMPDIR:-/tmp}/filter-logs.XXXXXXXX") || exit 2
exec 3>&2
write_report "$@" > "$report" 2>&1
result=$?
if [ "$result" -gt 1 ]; then
    cat < "$report" >&2
    rm -f -- "$report"
    exit "$result"
fi
lines=$(awk 'END { print NR }' < "$report")
if [ "$lines" -lt 100 ]; then
    cat < "$report"
    output_status=$?
    rm -f -- "$report"
    if [ "$output_status" -ne 0 ]; then
        exit "$output_status"
    fi
else
    printf '#: See report at "%s"\n' "$report"
fi
exit "$result"
