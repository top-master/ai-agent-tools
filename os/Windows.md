# Windows

This file holds Windows-specific guidance for shell commands and
system-call patterns that behave differently on Windows than on
Linux and/or macOS. Load it when the host platform is Windows. Sections
here ADD to whatever the generic rule files say; nothing here
replaces a generic rule.

## A trailing `\` does not continue a command line on Windows

In `sh`, `bash` and `zsh`, a `\` at the very end of a line joins the
next line to the same command. The Windows shells do not treat it
that way: `cmd.exe` passes the `\` on as an ordinary argument and
runs the first line alone, and PowerShell fails on it. A multi-line
command copied from a POSIX example therefore breaks, or runs with
its later switches missing.

- In `cmd.exe` (and `.bat` / `.cmd` files), end each continued line
  with `^` instead:

      tool.exe first-arg ^
          /SWITCH-A:yes ^
          /SWITCH-B:no

- In PowerShell, end each continued line with a backtick instead:

      tool.exe first-arg `
          /SWITCH-A:yes `
          /SWITCH-B:no

- In both shells the continuation mark must be the LAST character of
  the line: a trailing space after `^` or the backtick silently ends
  the command there.
- When a doc or comment shows one command for readers on any
  platform, either keep the command on one line, or show one variant
  per shell (`\` for POSIX shells, `^` for `cmd.exe`, a backtick for
  PowerShell) and label each variant with its shell.

## Running `.sh` files that need MSVC on Windows

A `.sh` script that compiles native code (a build script, a configure
step) needs both a POSIX shell and the MSVC compiler environment
(`cl.exe`, `INCLUDE`, `LIB`, `PATH`). Set up the MSVC environment
first in `cmd.exe`, then launch git-bash's headless `bash.exe` from
that same process; hence `bash.exe` inherits the MSVC variables.

The two-step pattern, run from PowerShell (or from a background task):

    cmd.exe /c "call `"D:\WinDDK\msvc2010\VC\my_make_x86.bat`" --skip-make ^
        && set PATH=%userProfile%\AppData\Local\bin\NASM;%path% ^
        && `"C:\Program Files\tools\Git\bin\bash.exe`" `"<script>`" <args>"

What each piece does:

- `my_make_x86.bat --skip-make` runs the MSVC setup chain
  (`my_settings.bat --arch x86`, then `my_vcvars32.bat`) and sets
  `INCLUDE`, `LIB`, and `PATH` to find `cl.exe`, `link.exe`, and the
  Windows SDK headers and libraries. `--skip-make` tells it to stop
  after the environment setup and not run `jom`.
- `set PATH=...NASM;%path%` adds NASM to the path (needed by some
  build scripts).
- `bash.exe <script> <args>` runs the `.sh` file headlessly inside
  the MSVC-configured environment.

Use `bash.exe` (headless) instead of `git-bash.exe` (mintty window)
when capturing output from a tool or a background task. `git-bash.exe`
opens a GUI terminal that a headless agent cannot read;
`bash.exe` writes to the same stdout and stderr the caller reads.

- The bat chain lives at `D:\WinDDK\msvc2010\VC\`; the entry point is
  `gitbash_x86.bat` for interactive use, `my_make_x86.bat --skip-make`
  for headless env-only setup.
- `bash.exe` sits at `C:\Program Files\tools\Git\bin\bash.exe`.
