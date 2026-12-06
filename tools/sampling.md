# Sampling (statistical profiling)

Sampling finds where a program spends wall-clock time -- and where a hung one is
stuck -- with NO special build and NO instrumentation: pause the running process
at a fixed interval (about every 500 ms), capture its call stack, and repeat
until it finishes the work being profiled. Then aggregate the captured stacks --
for a busy loop the hot frame dominates the samples; for a hang the steady-state
stack of the stuck thread IS the answer.

Reach for sampling BEFORE blaming a slow or hung run on the toolchain, the
machine, or "load". A stack captured from the live process is evidence; "it is
slow under X" with no sample is a guess. The discipline is the same in every
language; the per-language mechanics live under their own section below.

## On Windows, read `sampling-windows.md` instead

The commands below are the POSIX ones: gdb, `eu-stack`, and `/proc`. On a
Windows host read [`sampling-windows.md`](./sampling-windows.md) and follow
it, since the `cdb.exe` commands it holds live only there and the commands
below do not run on that host.

## C++

Compiled C++ has no built-in sampler, so drive one with a debugger. gdb
wall-clock sampling is the workhorse: it captures a thread in WHATEVER state it
is in -- on-CPU or blocked in a syscall -- which is exactly what a hang needs.
`perf record` only samples on-CPU time, so it barely sees a process parked in
`select()` / `futex()`; keep `perf` for CPU-bound hotspots and use gdb for
hangs and blocked waits.

### gdb wall-clock sampling

1. Attach permission. Check `cat /proc/sys/kernel/yama/ptrace_scope`:
   - `0` -- gdb attaches to any process you own; nothing else is needed.
   - `1` (the common default) -- you may only trace your own DESCENDANTS. Either
     launch the target under gdb, or start it through a tiny shim that marks
     itself debuggable-by-anyone and then execs the target, so a separate gdb may
     attach:

         /* allowtrace.c  --  cc -O0 allowtrace.c -o allowtrace */
         #include <sys/prctl.h>
         #include <unistd.h>
         int main(int argc, char **argv) {
             prctl(PR_SET_PTRACER, -1L, 0, 0, 0); /* PR_SET_PTRACER_ANY */
             if (argc < 2) return 2;
             execvp(argv[1], argv + 1);
             return 127;
         }

     Run the target as `./allowtrace ./program args...`, then any gdb may attach
     to its pid. Neither path needs root or passwordless sudo; do NOT rely on
     being able to set `ptrace_scope` to 0.

2. Sample loop. Aim for a real time DISTRIBUTION, not a couple of peeks: about
   3 samples a second -- one every ~330 ms -- so a 60 s run yields ~180 stacks
   and the hot (or stuck) frame stands out clearly. If the busiest frame still
   does not separate from the noise, tighten to one every ~220 ms. (A pure hang
   is the exception: its stack is identical every time, so a handful confirm it,
   and you can stop early.)

   Whether you can actually reach that rate depends on HOW you grab each stack:

   - **`eu-stack` (elfutils) -- the high-frequency grabber, use this by
     default.** `eu-stack -p PID` unwinds every thread in a few milliseconds, so
     the `sleep` IS the interval and ~3/s is real. Install elfutils if it is
     missing (`eu-stack` ships in the `elfutils` package). It also honours
     `PR_SET_PTRACER`, so the `allowtrace` shim above works the same way:

         for i in $(seq 1 180); do
           kill -0 "$PID" 2>/dev/null || break
           { echo "== sample $i =="; eu-stack -p "$PID"
           } >> samples.txt 2>/dev/null
           sleep 0.33
         done

   - **gdb re-attach -- universal fallback, but LOW frequency.** A fresh
     `gdb -p PID` reloads the target's symbols on every attach (~1-2 s on a big
     Qt/Fil-C binary), so an attach-per-sample loop tops out near one stack
     every 1-5 s, no matter how short the `sleep`: a `sleep 0.5` loop yields ~10
     stacks a minute, NOT ~120. That is enough to read a steady hang, never a
     time distribution. Trim the attach cost with the init commands (before
     attach) `set debuginfod enabled off` and `set auto-load no`:

         for i in $(seq 1 N); do
           kill -0 "$PID" 2>/dev/null || break
           { echo "== sample $i =="
             gdb -p "$PID" -batch -iex 'set debuginfod enabled off' \
                 -iex 'set auto-load no' -ex 'set pagination off' \
                 -ex 'thread apply all bt'
           } >> samples.txt 2>/dev/null
           sleep 0.33
         done

   Do NOT try to raise gdb's rate by keeping ONE gdb attached and looping
   `continue &` / `interrupt` from a Python script: a `time.sleep` inside gdb
   blocks the very event loop that delivers the async stop, so every backtrace
   races a still-running thread and comes back empty (verified -- it yields zero
   usable stacks). For high frequency reach for `eu-stack`; keep gdb re-attach
   for confirming a hang.

3. Aggregate. For a HANG, read the stuck thread's full stack from any one
   sample -- it is the same every time. For a time distribution, rank frames by
   how many samples they appear in (the `(in )?` makes it match both gdb's
   `#N 0xADDR in func` and eu-stack's `#N 0xADDR func`):

       grep -oE '#[0-9]+ +0x[0-9a-f]+ +(in )?[A-Za-z_][A-Za-z0-9_:<>,~* ()]+' samples.txt \
         | sed -E 's/#[0-9]+ +0x[0-9a-f]+ +(in )?//; s/ *\(.*//' \
         | sort | uniq -c | sort -rn | head

   The frames in the most samples are where the time (or the block) is.

### Fil-C

Everything above applies unchanged; Fil-C adds only a symbol-name twist and one
mindset rule.

- A Fil-C process is NOT slow just because it is Fil-C. Fil-C is C++ with
  Java-style memory-safety checks compiled IN -- but it is still compiled C++,
  running at C++ speed, not an interpreter or a JVM. A Fil-C build connects,
  computes, and serves in the same millisecond ballpark a native build does. The
  real, EXPECTED cost of Fil-C is SPACE (bigger binaries, higher RSS), NOT
  wall-clock time. So a multi-second stall or a watchdog timeout is a LOGIC bug
  -- a missed socket notification, an un-woken `select()`, a lock never released
  -- not "Fil-C overhead". Sample it and read the stuck stack; never write a hang
  or a slow path off as the toolchain's fault without one.
- Demangle the frames. Fil-C names each compiled function
  `pizlonatedFIP<digits>__ZN...` (C++) or `pizlonatedFI<digits>_<name>` (C).
  Strip the `pizlonated...` prefix, then pass the rest through `c++filt`:

      sed -E 's/pizlonatedFIP?[0-9]+_//; s/pizlonatedFI[0-9]+_//' | c++filt

  e.g. `pizlonatedFIP188483745__ZN20QEventDispatcherUNIX6selectE...` becomes
  `QEventDispatcherUNIX::select(...)`.
- Know the runtime layer so you can skip past it to the real code. Frames named
  `filc_native_*`, `native_thunk_*`, `zsys_*`, anything in
  `libpas/filc_runtime.c`, and the pizfix libc (`libc.so.6666`) are Fil-C's own
  runtime / libc shim; the meaningful Qt or application frames sit above and
  below them. A `?? ()` frame is compiled code with no debug line in a release
  build -- the named library frames around it still locate the operation (and
  see `lang/fil-c.md` on building WITH `-g` when you need file:line).
