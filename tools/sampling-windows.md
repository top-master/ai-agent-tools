# Sampling on Windows (statistical profiling)

Read this file only on a Windows host. It finds where a Windows program
spends wall-clock time the same way `sampling.md` does on a POSIX host:
pause the running process at a fixed interval, capture every thread's call
stack, and aggregate the stacks. The sampler is the command-line debugger of
the Debugging Tools for Windows package, `cdb.exe`.

## Find `cdb.exe`

The package installs into one of two folders:

- `C:\Program Files\Debugging Tools for Windows (x64)`
- `C:\Program Files (x86)\Debugging Tools for Windows (x86)`

Match its bitness to the target: the x86 debugger attaches to a 32-bit
program, the x64 one to a 64-bit program. An attach across that line fails at
once with `Win32 error 0n87`, "The parameter is incorrect", before a single
symbol loads, hence start with the x86 copy when the target's bitness is not
known. Point one shell variable at the right one, since a path with spaces
does not survive an unquoted use:

    CDB="/c/Program Files (x86)/Debugging Tools for Windows (x86)/cdb.exe"

## Sample in a loop

`cdb -p <pid>` attaches to a running process, `-c` runs the commands it is
given, and `qd` quits the debugger while leaving the target alive, hence one
attach per sample costs the target nothing but the pause:

- `~*kb` prints the call stack of every thread, with the first three
  parameters of each frame.
- `-loga <file>` appends the session output to that file, while `-logo`
  overwrites it; hence a loop of attaches builds one growing log.
- `$!` in Git Bash or MSYS is the pid of the shell's own child record, not
  the Windows pid that `-p` takes, and an attach to it fails with
  `Win32 error 0n5`, "Access is denied". Start the target through PowerShell,
  which answers the real one:

    PID=$(powershell.exe -NoProfile -Command "(Start-Process \
      -FilePath 'app.exe' -ArgumentList '--check' -PassThru \
      -WindowStyle Hidden).Id" | tr -d '\r')
    while tasklist //FI "PID eq $PID" | grep -qi app; do
      printf '== sample ==\n' >> samples.txt
      "$CDB" -p "$PID" -loga samples.txt -c '~*kb; qd'
    done

- `tasklist //FI "PID eq $PID"` tells whether the target still runs, as
  `kill -0` does for a pid the shell started itself.
- One attach takes about a second, hence that interval is the real rate; plan
  a run of at least half a minute so the hot frame separates from the noise.
- The attach stops every thread for the moment of the capture, hence never
  sample a latency-sensitive service this way.
- Keep `-c` on one line: `cdb` reads the commands from left to right.
- Drop the `-loga` argument to read the stacks on stdout instead, then
  redirect it as usual.

## Let it name the functions

A frame prints as `mymod!Widget::paint+0x40` only when the debugger finds the
symbols of that module. It looks for the program database file, `.pdb`, next
to the executable and in the folder of its own module, hence:

- Build the profiled variant with `/Zi` for the compiler and `/DEBUG` for the
  linker; both together write the `.pdb` beside the executable.
- A parallel build that writes one `.pdb` fails with `fatal error C1033:
  cannot open program database` as soon as two compilers reach it at once,
  which the `/FS` that settles it reached only the later compilers. `/Z7`
  keeps the debug information in each object file instead, and the linker
  builds the `.pdb` from those, which also parallelizes.
- Keep the packing step of a release build away from a profiled one: an
  executable packer rewrites the image, hence the addresses in the stacks no
  longer find their symbols.
- A release build without those flags prints `mymod+0x12ab` only, an address
  that names nothing; a `/MAP` file then gives the nearest public symbol, and
  a link with `/OPT:REF` drops the functions nothing calls.
- Optimized code inlines the small functions, hence the frame that survives
  names the caller of what you were looking for.

## Aggregate the stacks

Every frame line carries a symbol once the symbols load; the frames that
appear in the most samples hold the time:

    grep -oE '[A-Za-z0-9_.]+![^ ]+' samples.txt \
      | sed -E 's/\+0x[0-9a-f]+$//' \
      | sort | uniq -c | sort -rn | head -20

A program with a worker pool has most of its threads in a wait at any
capture, hence read the frame each thread was in as well: the threads in the
module you built hold the busy time, and the ones in `ntdll` hold nothing.

## Read a hang

A hung target prints the same stack in every sample, hence a handful of
samples settles it, and one sample is enough to see which call it sits in.
Save the whole state for a later look with `.dump /ma hang.dmp` in place of
`qd`, then open that dump and run `!analyze -hang` on it:

    "$CDB" -p "$PID" -c '.dump /ma hang.dmp; qd'
    "$CDB" -z hang.dmp -c '!analyze -hang; q'

- `!cs -l` lists the held critical sections in a live session, which names
  the lock a stuck thread waits for.
- A dump is as large as the process, hence delete it once the hang is read.
