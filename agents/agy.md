# AGY rules

## Qt and/or XD

### Prefer Qt interfaces over Windows/platform APIs

Avoid calling Windows (Win32) methods or functions whenever a Qt alternative exists. For example, use `QThread::msleep()` instead of Win32 `Sleep()`.

Platform-specific APIs should only be reached for when Qt provides no equivalent facility (such as hard link creation via `CreateHardLinkW` on NTFS where copy or symlink behavior does not suffice), and must always be confined to `.cpp` implementation files behind proper platform guards.

### Check the `.pro` file before assuming `QT_NO_THREAD`

Check the project's `.pro` / `.pri` files to verify whether threading is disabled rather than assuming `QT_NO_THREAD` may ever be set or adding speculative `#ifndef QT_NO_THREAD` guards.

- Modules and tools linking to `QtBootstrap` are known to define `QT_NO_THREAD` (as bootstrap builds provide a minimal single-threaded subset of QtCore).
- Projects linking standard `QtCore` (such as the `format` tool with `QT = core-private`) always build with threading enabled; do not clutter such code with speculative `QT_NO_THREAD` checks or non-threaded fallbacks.

### Never `#define MOC_NO_TOKEN`

Never define `#define MOC_NO_TOKEN` in any source or header file. Moc understands C++ fully, and suppressing or skipping moc tokens via `MOC_NO_TOKEN` is strictly forbidden.

When Win32 or other platform headers define macros or types that collide with moc tokens (such as `CHAR`, `BOOL`, `VOID`, `DELETE`), resolve the conflict cleanly by properly decoupling headers (for example, forward-declaring types in headers rather than including full AST/document headers) so that `token.h` is not pulled into translation units that include platform headers.

## Git

### Do not unstage staged changes

Unstaging already staged changes is forbidden, and only adding on top of
those is allowed.

## Shell tools

### Use `grep` and the Linux tools that Git Bash provides

On Windows, use `grep` and the other Linux tools that Git Bash provides
(`sed`, `awk`, `gawk`, `find`, `head`, `tail`, `wc`, `sort`, `xargs`) instead
of PowerShell cmdlets (`Select-String`, `Get-ChildItem`) and/or chunked
`view_file` reads when searching and filtering files, logs, and code.

- `grep.exe` runs noticeably faster than `Select-String` on recursive
  source searches; fall back to `Select-String` only when `grep.exe` is
  missing or fails to run on a target path.
- Git Bash binaries sit under `C:\Program Files\tools\Git\usr\bin`
  (`grep.exe`, `sed.exe`, `awk.exe`, `gawk.exe`, `find.exe`, `head.exe`,
  `tail.exe`, `wc.exe`, `sort.exe`), with `bash.exe` at
  `C:\Program Files\tools\Git\bin\bash.exe`. Because `usr\bin` is not always
  on the default PowerShell `PATH`, and Windows `System32\find.exe` and
  `System32\sort.exe` shadow GNU `find` and `sort`, invoke each tool with an
  explicit path (or run via `bash.exe`).
- In PowerShell, start quoted executable paths with the call operator `&`:
  `& "C:\Program Files\tools\Git\usr\bin\grep.exe" -rn "pattern" path/`.
- Choose the right `grep` mode to avoid quoting and regex errors:
  - Use `-F` for fixed literal substrings containing punctuation or
    parentheses (for example, `grep -rnF ".edit(" path/`).
  - Use `-E` for alternation without backslashes (`grep -rnE "foo|bar" path/`),
    and escape literal metacharacters (`\.edit\(`).
  - Remember `grep` exits with `1` when zero matches are found and `2` on an
    error (`Unmatched ( or \(`); check `$LASTEXITCODE` in PowerShell when zero
    matches are valid.
- Locate symbols, call sites, and patterns with `grep -rn` first, then
  read only the matching line ranges with `view_file`.
- Check paths with GNU `find` (`& "C:\Program Files\tools\Git\usr\bin\find.exe" ...`)
  instead of walking directories or reading whole files to hunt for a line.

## Interpreting review remarks

- When the user remarks "should have already a comment" on an issue or line
  of code, read it as: if there is no comment explaining the expected behavior,
  fix both the underlying logic and add the missing comment.
