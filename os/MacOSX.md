# macOS

This file holds macOS-specific guidance for shell commands and
system-call patterns that behave differently on macOS than on
Linux. Load it when the host platform is macOS (Darwin). Sections
here ADD to whatever the generic rule files say; nothing here
replaces a generic rule.

## `sed` on macOS is BSD sed, not GNU sed

macOS ships BSD `sed` from the base system, not GNU `sed`. The
two accept different address forms and different `-i` argument
shapes. A `sed` expression that works on a Linux box may silently
no-op on macOS; the file you meant to edit comes back identical
to its previous state. That is the worst possible failure mode:
no error, no warning, just nothing changed.

- **In-place edit needs a suffix or empty string.** BSD `-i`
  requires a backup-suffix argument:
  - `sed -i '' 'EXPR' FILE` (no backup file; the `''` is
    mandatory)
  - `sed -i.bak 'EXPR' FILE` (creates `FILE.bak` alongside)

  Plain `-i 'EXPR' FILE` (the GNU form) treats `EXPR` as the
  backup suffix and `FILE` as the script body, which produces
  garbage results.
- **The `0,/pattern/` address is GNU-only.** Use `1,/pattern/`
  or address line 1 directly. On BSD, `0,/p/` is rejected
  outright on some versions and matches nothing on line 1 on
  others. The portable substitute for "first match including
  line 1" is `1s/old/new/` when you know line 1 IS the first
  match.
- **No `-r` flag.** BSD `sed` uses `-E` for extended regex; the
  long form `--regexp-extended` is GNU-only. GNU `sed` accepts
  both `-r` and `-E`, so prefer `-E` for cross-platform scripts.
- **`\b` and `\d` are GNU-only.** Use POSIX character classes
  (`[[:alpha:]]`, `[[:digit:]]`, `[[:space:]]`) and explicit
  word-boundary patterns (`[^[:alnum:]_]`) for portability.
- **Brace groups want literal newlines and/or `;`.** BSD `sed`
  is stricter about command separators inside `{...}` groups;
  a newline or `;` between commands is required, not optional.
- **Smoke-test the expression on a temp file first.** A
  BSD-vs-GNU mismatch is silent, so a five-second sanity check
  like `printf 'sample line\n' | sed -E 'EXPR'` shows whether
  the expression matched anything before you point it at a
  real file.
- **Reach for `awk` when the expression gets non-trivial.**
  `awk` syntax and semantics are the same on macOS and on
  Linux: no `-i` split, no address-form gotchas, no `\b`
  divergence. Switch when the `sed` expression starts needing
  branches, multiple addresses, or a hold-space dance. A
  common pattern for "first match anywhere, replace and stop":

      awk '!d && /pat/ {sub(/pat/, "rep"); d=1} 1' FILE > tmp \
          && mv tmp FILE

- **Multi-step scripts go in a file, not inline.** When `sed`
  is the right tool but the expression has multiple steps,
  put it in a small shell-script file (e.g. invoked via
  `GIT_SEQUENCE_EDITOR=/tmp/foo.sh git rebase -i ...`). The
  quoting-inside-quoting that happens when a multi-step `sed`
  expression is embedded in an env-var value is a common
  source of silent breakage; a file dodges it entirely.
