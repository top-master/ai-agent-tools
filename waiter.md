# Waiter: watch a process in the background, report once when it ends

Loaded when a turn needs to wait for a long-running process or shell (a
build, a test run, a deploy, a long download) to finish, and then act on
its result, without freezing the turn while it runs. The aim is a single
clean "it finished, here is the outcome" wake-up instead of a foreground
poll that blocks everything.

## Why you cannot just run it in the foreground

A foreground shell command is killed once it exceeds the harness command
timeout (about two minutes; a build, a full-repo clone, or a large
download routinely runs longer). The kill is indiscriminate -- it can
leave the job half-done (a partial checkout, a truncated archive) that you
then have to detect and clean up. So the decision to background is not a
nicety: any command that MIGHT outlast that window must start as a
background task from the very first launch, not be tried in the foreground
"to see if it is quick." When in doubt about a job's duration, background
it. And never chain short foreground `sleep`s to wait one out -- the
harness blocks that; use a background waiter.

## One job means one shell

Backgrounding forces a choice, and only one answer is right. Do NOT launch
the job detached (`nohup <cmd> &`) AND then start a separate waiter to
watch it: that is two shells for one job -- the extra poller is visible as
a stray second shell and buys nothing. Instead use the preferred shape
below, where the long command and its summary are the SAME background
task. Reserve the attach shape (a separate waiter on a pid) for the case
it exists for: a process that was already started detached by something
outside your control. If you launched it, you did not need `nohup` -- you
needed one background task that runs it.

## The mechanism this relies on

A background task keeps running across turns, and when it ends the agent
is re-invoked with that task's final output. So a "waiter" is just a
background task whose whole job is: wait for the target to finish, then
print a short summary. When it ends, the agent wakes up with the summary
already in hand and carries on.

## Preferred shape: run the job inside the waiter

The simplest and most reliable waiter runs the long command itself and
reports right after it, all in one background task. Because the task ends
only when the command and its child processes end, there is no process id
to track and no way to report too early.

    # Run this whole block as ONE background task.
    <long-command> > run.log 2>&1
    echo "exit=$?"
    grep -c -i error run.log      # or whatever names the real outcome
    tail -n 5 run.log

The agent starts this once, then goes on with other work; it is woken
when the command has finished and the summary is ready.

## Attach shape: for a process already running detached

When the target was started separately (for example `nohup <cmd> &`, or a
process someone else launched), attach a waiter to its process id.
`kill -0 <pid>` sends no signal at all; it simply succeeds while the
process is alive and fails once it is gone, which is exactly the liveness
test the loop needs:

    job=$!                        # capture the pid AT launch, not later
    # ...then, as a background task:
    while kill -0 "$job" 2>/dev/null; do sleep 15; done
    echo "finished"
    tail -n 5 run.log

Capture the pid the moment you launch it (`$!`). Do not go looking for it
afterward by a name pattern (see the pitfalls).

## Choose the sleep interval by what you are waiting for

- A local build or test that finishes in minutes: `sleep 10` to
  `sleep 30`.
- Polling something remote (a CI run, a deploy): `sleep 30` or more, since
  each check costs a network round trip.

Never poll with a foreground `sleep`; that blocks the whole turn. The
waiter has to be a background task.

## Pitfalls

- **A launcher that exits before its work does.** Some commands fork a
  child and return right away (a wrapper that starts a builder, then
  exits). Watching the launcher's pid then reports "done" while the real
  work is still going. Prefer the run-the-job-inside-the-waiter shape; if
  you must attach by pid, watch the pid that does the real work, or loop
  until no process of the job is left.
  - **The self-inflicted version: `nohup <cmd> & echo started` AS the
    background task.** Backgrounding the job a SECOND time inside a task
    that is already backgrounded makes the task's foreground shell finish
    at the `echo` -- so the harness fires "task completed, exit 0" (and the
    output shows `[exited with code 0]`) the instant it launches, while
    `<cmd>` runs on, detached and unwatched. Trusting that false completion
    is how you then act on a HALF-DONE result: e.g. run a test against a
    still-relinking library and hit a spurious crash (seen 2026-09-29: a
    `nohup ./build.sh … & echo` reported done immediately; the network lib
    had not relinked, so the test ran against a stale `libQt5Network` whose
    old vtable tripped a Fil-C `argument size mismatch` panic -- twice, for
    the same reason, before it was spotted). The trailing `&` is the whole
    bug: the run_in_background task IS the background, so run `<cmd>` as the
    task's own foreground command with NO `&` (preferred shape) -- then the
    task ends exactly when `<cmd>` does. If it was already detached by
    something else, attach with `$!`/`kill -0` per the attach shape, and
    ALWAYS confirm the artifact actually advanced (library symbols, binary
    mtime, output tail) before acting on "it finished."
- **A pattern that matches the searcher itself -- the self-wait
  deadlock.** Finding a pid with `pgrep -f "<pattern>"` can match the very
  shell doing the search, because a process's own command line contains
  the pattern text passed to `pgrep`: a waiter that runs
  `P=$(pgrep -f 'git push -u origin master')`, or loops on
  `while pgrep -f verify.sh`, matches ITS OWN command line and so finds
  its own pid. This is far worse than a wrong count. If the waiter then
  waits on that pid -- `tail --pid=$P -f /dev/null`, `while kill -0 $P`,
  or the bare `while pgrep -f <pat>` -- it is waiting on ITSELF, so the
  loop can never end: the watched job finished long ago, yet the waiter
  lingers as a stray shell indefinitely (the classic "why is there still
  one shell running, hours later, that mentions the job"). The same
  self-match can also aim a later `kill` at the wrong process. Fixes, best
  first: (1) prefer the run-the-job-inside-the-waiter shape so there is no
  pid to look up at all; (2) if you launched it detached, capture `$!` on
  the very next line and wait on THAT pid -- never re-derive it by name;
  (3) if you must `pgrep` because something else started the target,
  exclude your own shell (`pgrep -f "<pat>" | grep -vw "$$"`) AND treat an
  empty result as "already gone, stop waiting", not "keep looping"; (4) or
  sidestep pids with a sentinel file -- have the job `touch done.flag` as
  its last act and loop `while [ ! -f done.flag ]`, since the flag name
  shares no text with the wait loop and cannot self-match (but pair it
  with a liveness check, or a `trap 'touch done.flag' EXIT`, so a crash
  before the touch still ends the wait -- an un-paired flag hangs exactly
  like the log-marker pitfall below).
- **Gating the wait on a log string instead of on BOTH the string and the
  process.** A loop that ends only when the log contains some success
  marker (for example `grep -q "Totals"` on a test log, or
  "BUILD SUCCESSFUL") never ends when the job CRASHES before printing that
  marker -- it spins forever, and lingers as a stray shell long after the
  real work is gone. **If you ever write `while ! grep -q <marker>; do
  sleep; done`, that is the bug.** The fix is NOT to drop the grep -- a
  marker is often exactly what you want to detect -- it is to end the loop
  when EITHER the marker appears OR the process dies, so a crash before the
  marker still stops it. Gate on both. The steps below are fragile (a lost
  pid, a blocked pipe, or reaping at the wrong time each break it), so
  follow this exact shape:

      # 1. Launch so BOTH the pid AND the full output are captured, and
      #    nothing is lost: redirect stdout+stderr to a log, background it,
      #    and grab $! on the VERY NEXT line (before any other command can
      #    overwrite $!). The output keeps flowing into run.log on its own.
      mycmd --flags > run.log 2>&1 &
      job=$!

      # 2. Wait on BOTH conditions. kill -0 sends NO signal -- it just
      #    succeeds while $job lives and fails once it is gone -- and it
      #    never touches the process's output (that streams into run.log
      #    independently, so the loop does not block or consume it). The
      #    grep is a SECOND exit, layered on top, never the only one:
      while kill -0 "$job" 2>/dev/null && ! grep -q "READY-OR-DONE" run.log; do
          sleep 5
      done

      # 3. Reap and read. If the loop ended because the process EXITED,
      #    `wait` returns its real exit code; if it ended on the marker
      #    while the process is still up (e.g. a server that printed READY
      #    and keeps running), DON'T wait for it -- just proceed. Read the
      #    log for the summary only now, never as the loop's condition:
      if ! kill -0 "$job" 2>/dev/null; then wait "$job"; rc=$?; else rc=0; fi
      grep -E '^(Totals|FAIL|error:)' run.log; tail -n 5 run.log; echo "exit=$rc"

  Better yet, avoid the marker entirely: use the run-the-job-inside-the-
  waiter shape, where the summary line is the last thing the one task
  prints, so the task ends exactly when the work ends -- no pid to track
  and no marker to race.
- **Killing the job you are watching.** Do not `pkill`/`kill` by name
  pattern to "clean up" or to re-check a job -- a broad pattern matches
  the still-running job (and can match the agent itself, per the previous
  point), so you kill the very work you were waiting on and get a partial,
  useless result. If you used the run-the-job-inside-the-waiter shape
  there is nothing to kill; if you truly must stop a background task, stop
  it by the task handle the harness gave you, not by a name pattern.
- **Reporting nothing you can act on.** Put the facts that decide the next
  step into the summary: the exit code, an error count, the artifact that
  should now exist, the last few log lines. That text is all the agent
  sees when it wakes.

## Testing: what to record from a test-run log

The waiter's summary is only as good as what it greps out of the log,
and for a test binary the classic trap is recording the *count* but not
*what failed* -- you then have to run the whole thing again to learn the
row. In one pass capture all four: the totals line, the individual
failure lines with their context, the crash/timeout markers, and the
process exit code.

### Qt / XD (QtTest)

A QtTest binary prints one line per test row -- `PASS`, `FAIL!`, `SKIP`,
`XFAIL`, `XPASS`, `BPASS`, `BFAIL` -- and ends with
`Totals: N passed, M failed, K skipped, B blacklisted`. Grepping only
`^Totals` is the mistake that costs a whole extra run: it keeps
`M failed` but throws away every `FAIL!` line and the `Actual (...)`,
`Expected (...)`, `Loc: [file(line)]` detail beneath it, so you learn
*how many* failed but never *which* or *why*.

Worse, a run can finish with **no `Totals` line at all**. Two ways:
- a crash -- under Fil-C a `filc panic: ... memory safety` /
  `filc safety error:` with a semantic stack, or an ordinary
  `Received signal` / segfault dump;
- the testlib **WatchDog** -- a row that hangs past ~5 min is killed
  with `QFATAL ... Test function timed out`, which aborts the whole
  binary.

A summary that keys off `Totals` (or, worse, a waiter that *waits* for
it -- see the pitfalls) silently misses both. So always also record the
**exit code** and grep the crash markers. The code is meaningful: QtTest
returns the number of failed tests (capped at 255). `rc=0` *with* a
`Totals` showing `0 failed` is the only clean result; `rc>0` with a
`Totals` means that many real failures; `rc>0` with **no** `Totals`
means a crash or watchdog-timeout -- read the tail and the panic markers
to see where.

A one-pass capture that loses nothing:

    timeout 1700 ./tst_foo -nocrashhandler > run.log 2>&1; rc=$?
    grep -E '^Totals' run.log | tail -1        # the count (ABSENT on crash/hang)
    grep -E '^(FAIL!|XPASS|QFATAL)' run.log     # which rows went wrong (+ following Actual/Expected/Loc)
    grep -cE 'filc panic|filc safety error|Received signal|ASSERT' run.log   # crash markers
    echo "rc=$rc"

XD/Fil-C specifics:
- Pass `-nocrashhandler` so a crash dumps and exits instead of stalling
  in the built-in gdb handler, which otherwise hangs the waiter to its
  timeout.
- `blacklisted` is not `skipped`: a blacklisted row *ran* but a
  `BLACKLIST` file masked its result. In XD that is never an acceptable
  outcome -- fix the row or `QSKIP` it. `skipped` is an explicit `QSKIP`
  and is fine.
- Failures name the **data tag** in parens --
  `FAIL!  : tst_QNetworkReply::getErrors(ftp-file-not-readable)`; that
  tag, not just the function, is what you gate or fix.
- Tests run in **declaration order** (the `private slots:` order), not
  source order, so "what ran just before the crash" is not the line
  above it in the file.
- A **flaky** row fails only some runs, so one green re-run does not
  clear a failure a sweep reported -- re-run several times, each
  capturing the `FAIL!` detail, to pin the row before deciding
  fix-vs-skip.

## When a stream of events fits better than a single wait

If the need is one notification per occurrence (each error line, each CI
step) rather than a single "it is done now", a per-line watcher fits
better than this wait-once recipe. Use the streaming-monitor mechanism
for that; use this waiter for "run it, and tell me the result once it has
finished."
