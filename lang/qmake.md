# qmake language: usage and limitations

The shared rule base redirects here whenever a turn is about to edit or create a
qmake-script file — a `.pro`, `.pri`, or `.prf` (and `.qmake.conf`, which is the
same language). These are hard-won notes distilled from comments across the
project's qmake files. Read them before writing qmake: several of its behaviours
are surprising and fail **silently** — a wrong result, not an error — so verify
non-trivial logic with `qmake -E` rather than assuming.

## Where qmake knowledge lives (comment discipline)

Keep this file the ONE home for qmake's usage and limitations, so a project's
qmake scripts stay readable:

- **A project's `.pro`/`.pri`/`.prf`/`.qmake.conf` comments state only what THAT
  code itself intends to do — its own goal, nothing else.** They must NOT explain
  qmake's behaviour, qmake gotchas/limitations, or "we do X here to work around Y
  in qmake / because qmake does Z" rationale. That knowledge is not
  project-specific — it belongs in this file, and the code stays about itself.
- **Exception: PLATFORM limitations** — a target OS or toolchain constraint (e.g.
  "MSVC assembles perlasm via NASM", "Fil-C rejects inline asm") MAY stay in a
  project comment, because it explains a platform-specific choice the reader needs
  in place.
- **When editing qmake and you would otherwise write a limitation/gotcha note into
  a project file, leave it out of the project file.** If that limitation is already
  covered here, just omit it silently. If it is NOT already in this file, ASK the
  user whether to add it here (ask only when it is genuinely absent), and add it if
  they agree.

## Sharp edges (these bite silently)

- **`contains()` / `isEmpty()` / `equals()` take a VARIABLE NAME as the first
  argument, not a value.** `contains(_x, re)` tests the variable `_x`;
  `contains($$section(...), re)` tests a variable literally *named* by that value
  (almost always empty → wrong). Assign to a temp first: `_t = $$section(...)`
  then `contains(_t, re)`.
- **`contains(var, re)` matches with `QRegExp::exactMatch` — the WHOLE value.**
  Wrap sub-string patterns as `.*…*` (e.g. `contains(_l, ".*DEFAULTS.*")`). For a
  list variable it tests per-value (any value matching → true).
- **`\s` is unreliable inside a `contains()` pattern** — use `.*` for whitespace
  runs. (`$$replace()` is a real regex substitution and DOES honour `\s`, `\w`,
  `^`/`$`, and backrefs `\\1`.)
- **A bare `$$var` inside a `contains()` regex does not expand — brace it:**
  `contains(_b, ".*$${_mod}.*")`.
- **`for(v, $$cat(...))` / `for(v, $$files(...))` do NOT iterate an inline
  function call.** Assign first: `_lines = $$cat(f, lines)` then `for(v, _lines)`.
- **`$$files(pattern)` does not expand `*` in a NON-terminal path segment.**
  `$$files(a/*/b)` → nothing; enumerate `$$files(a/*)` and test each
  (`_x = $$d/b; exists($$_x): …`).
- **`;` is NOT a statement separator.** One statement per line; newlines separate.
- **`}` and `else` must share a line** (`} else {`, or `} else: stmt`); a `}` then
  `else:` on the next line does not parse.
- **`#` starts a comment even INSIDE a double-quoted string.** To emit a literal
  `#` (e.g. writing a comment into a generated file) use the built-in
  `$$LITERAL_HASH`.
- **`message()` / `warning()` / `error()` write to STDERR**, and
  `error()`/`warning()` split their argument on COMMAS (a comma reads as a second
  argument → "requires one argument"). Keep commas out of the text.
- **Command-line `VAR=val` is applied AFTER `.qmake.conf` is read**, so
  `.qmake.conf` cannot see it (edit the in-file default to test that path).
- **`-after VAR=val` is applied only after the whole `.pro` is read**, so a
  feature the `.pro` itself loads (`load(qt_module)`, `CONFIG += testcase`)
  has already run with the earlier value. A `CONFIG` change passed that way
  thus splits one project's decisions in two: a Qt module names its own
  target while `debug_and_release` is still set (`Qt5Core.dll`, no `d`) but
  resolves its `QT` dependencies after it is gone (`libQt5Cored.a`), so builds
  link stale libraries or fail with undefined symbols. To override a value a
  feature re-adds, pass it as a plain command-line value and give the feature
  a flag to honour (XD's `no_debug_and_release`), not `-after`.

## Quoting: `$$quote()`, `$$shell_quote()`, `$$system_quote()`

A quote mark typed into qmake code (`'...'` or `"..."`) is qmake's own syntax:
it only groups words, and qmake removes it. It never reaches a generated
Makefile or a shell. `$$quote(printf '%s\t%s\n' ...)` writes
`printf %s\t%s\n` into the recipe. An unbalanced quote (`it's`) is a parse
error ("Missing closing ' quote"). So each function has its own job; pick by
where the text ends up:

- **`$$quote(text)` -- keep text as ONE qmake value.** Use it when the text
  stays inside qmake or is pasted into a recipe as is: building up
  `QMAKE_POST_LINK` or `QMAKE_EXTRA_TARGETS` commands piece by piece, a list
  element that contains spaces (`a = one two` is two values,
  `a = $$quote(one two)` is one), or a value `message()` must print whole. It
  adds no shell quotes and does not turn `\t`/`\n` into characters (that is
  `$$escape_expand()`).
- **`$$shell_quote(text)` -- quote text for the shell `make` runs the recipe
  in.** Use it for every path or argument placed into a Makefile command that
  may hold a space, a `$`, a tab, or a quote: file paths in `QMAKE_POST_LINK`,
  an `echo` argument, an argument to a tool. It quotes only when needed
  (`plain` stays `plain`, `a b` becomes `'a b'`), and it picks the quote style
  of the recipe shell: sh style (`'...'`) or cmd.exe style (`"..."`), by the
  same rule the spec uses for its own commands (see
  `mkspecs/features/spec_post.prf`: cmd.exe for an MSVC project generator or
  when `QMAKE_SH` is empty, else sh, on a Windows host too).
- **`$$system_quote(text)` -- quote text for qmake's own shell.** Use it for an
  argument to `system()` or `$$system()`, which run at qmake time on the HOST,
  not in the recipe shell (the two differ when cross-building, or on a Windows
  host with sh on PATH).
- A path also needs the right separator: `$$shell_path()` for a recipe,
  `$$system_path()` for `system()`; quote after converting.
- When a recipe line must differ per shell (cmd.exe has no `date`, sh has no
  `%DATE%`), branch on the same rule `$$shell_quote()` uses (the
  `spec_post.prf` condition above), never on `QMAKE_HOST.os` alone: a Windows
  host with sh on PATH runs sh recipes.

## Reading files, strings, dynamic variables

- `$$cat(file, lines)` → the file's lines, each preserved as ONE value (spaces and
  tabs intact). `$$cat(file, blob)` → the whole content as a single value.
- **`$$fromfile()`, `infile()` and `include()` add the file they read to
  `QMAKE_INTERNAL_INCLUDED_FILES`**: the files the Makefile depends on, each
  with an empty rule of its own. For a file the build writes itself (a scratch
  record, a cache), drop it again inside a function with
  `QMAKE_INTERNAL_INCLUDED_FILES -= <file>` plus
  `export(QMAKE_INTERNAL_INCLUDED_FILES)`. Otherwise every qmake run makes the
  Makefile depend on it, and nmake can read the empty rule of a file whose name
  starts with a dot and holds two more (`.<a>.<b>.<c>:`) as an inference rule,
  and stops with `U1092: too many names in rule`.
- `$$replace(var, re, repl)` — regex substitution; supports `^`/`$`, `\s`, `\w`,
  capture backrefs `\\1`.
- Handy replaces: `$$section(var, sep, first[, last])`, `$$split(var, sep)`,
  `$$join(var, glue)`, `$$first`/`$$last`/`$$size`, `$$basename`/`$$dirname`/
  `$$clean_path`/`$$relative_path`, `$$upper`/`$$lower`.
- **Dynamic variables:** read `FOO_$$key` with `$$eval(FOO_$$key)`; set it by
  writing `FOO_$$key = …` directly.
- **`$$PWD` inside an included `.pri` is that `.pri`'s OWN directory**, not the
  includer's. (`$$OUT_PWD` = build dir; `$$_PRO_FILE_PWD_` = top `.pro`'s dir.)

## Functions and scope

- `defineReplace(n){ … return(v) }` returns a value; `defineTest(n){ … return(true|false) }`
  is a condition. Arguments are `$$1`, `$$2`, …, `$$ARGS`.
- A function's locals stay local; it CAN READ the caller's variables, but to WRITE
  one back use `export(VAR)` — or prefer a `defineReplace` that returns the value,
  so nothing leaks into the caller's scope.
- **`write_file(name, contentsVar[, mode])` is a TEST function** — call it as
  `write_file(f, _lines): …` (NOT `$$write_file(...)`). Each value of the content
  variable is written as one line; `append` and other modes exist.
- Include-once idiom: `!defined(fnName, test) { … defineTest(fnName) … }`.
- `once(key)` (project `once_fn.prf`) returns true only the first time per key
  across all qmake passes.
- **A feature `.prf` whose basename matches a `CONFIG` value is auto-`load()`ed.**
  Put a helper you do NOT want auto-loaded OUTSIDE `mkspecs/features/` and
  `include()` it explicitly (why e.g. `save_space.prf` lives in `mkspecs/xd/`).
- **`load(<feature>)` runs a feature at most once per project.** A later
  `load()` of the same feature does nothing, wherever it stands (a `.pro`, a
  `.prf`, or a function), and the auto-load of a `CONFIG` value whose feature
  already ran does nothing either. Hence a second `load()` cannot redo what the
  feature did, for instance after a change to the `CONFIG` value it reads, and
  a `load()` inside a function does nothing when the project loaded that
  feature before. `include()` runs its file every time. Put work that must run
  again into a function that the feature defines, and call that function.
- **A `.qmake.conf` is auto-loaded ONLY from the consuming `.pro`'s own root
  directory.** A `.pri` pulled into another tree (e.g. a vendored library) does
  NOT get that tree's `.qmake.conf` automatically — `include()` it explicitly.

## Put a feature's logic in functions, not at file level

Every variable a `.pri` or `.prf` assigns at file level lands in the project's
own scope and stays there: the project, and every file loaded after it, sees
it. Inside a `defineTest` or `defineReplace` a variable is local to that call
and is gone when the call returns, unless the function writes it back with an
explicit `export(name)`.

- Put any sizeable logic of a `.pri`/`.prf` into functions: a `defineTest`
  that does the work, with `defineReplace` helpers that return values, and
  call it from file level (for example `have_target: saveSpace()`). Only the
  variables that the feature is meant to change leave the function, each by
  its own `export()` (such as `export(QMAKE_POST_LINK)`).
- Do not keep the logic at file level and dodge collisions with a name prefix
  (`ss_line`, `mymod_dir`): inside a function plain names (`line`, `dir`) are
  safe, and a prefix only hides that the variables leak.
- This is for NEW logic. When editing logic that already sits at file level,
  keep its shape and make the change in place; move it into functions only
  when the prompt explicitly asks for that feature to be reformatted as
  functions.
- `return()` and `break()` both work inside a function's `for(ever)` loop, so
  a search loop can return its result the moment it finds it.

## Build mechanics and makefile generators

- **`QMAKE_EXTRA_COMPILERS`** (declare `input`/`output`) runs at make time, but the
  input must EXIST at qmake time — a missing input is PRUNED and its object
  silently dropped. **`QMAKE_EXTRA_TARGETS`** emits raw make rules with no
  input-existence requirement (and no pattern rules — nmake has none). Use
  extra-targets for files generated DURING the build.
- **On the win32 makefile generators (MINGW and MSVC) qmake keeps only C/C++ in
  OBJECTS and emits no assembler rule** — a `.s`/`.asm` in `SOURCES` is silently
  never assembled or linked. Emit an explicit extra-target to assemble it.
- **Makefile layout differs by generator:** UNIX makes a single `Makefile`;
  win32-g++ (MINGW) and win32-msvc make `Makefile` (a dispatcher) plus
  `Makefile.Debug` and `Makefile.Release`. A `debug_and_release` project is
  evaluated once per variant (`build_pass`) PLUS once for the meta/dispatch pass —
  guard variant-specific work with `build_pass`.
- **A recursive `qmake -r` reads sub-projects in the order `SUBDIRS` lists them;
  `<name>.depends` plays no part in that order.** `.depends` (and
  `CONFIG += ordered`) only shape the rules of the generated Makefile, so `make`
  builds a dependency first, while `qmake -r` may read the dependent first. A
  plain `qmake` (no `-r`) writes only the top Makefile and leaves each
  sub-project to `make`, which then runs qmake per sub-project in dependency
  order (`make qmake_all` does only that). So anything logged at qmake time
  under `-r` follows the listed order: list a dependency before the entries
  that need it when that order matters.
- **Scopes:** `unix` / `win32` / `macx` / `msvc` / `gcc`. `msvc` is set by the
  win32-msvc specs (`CONFIG += msvc`), `gcc` by mingw/clang specs; `CONFIG += macx`
  on a non-mac spec can flip the `macx` scope for a one-off derivation.
- **Host vs target:** `QMAKE_HOST.os` (== `Windows` on Windows) / `QMAKE_HOST.arch`
  describe where qmake RUNS; `CROSS_COMPILE` is the target toolchain prefix.
- Toolchain vars: `QMAKE_EXT_OBJ` (`.o` vs `.obj`); `QMAKE_MKDIR` is `mkdir -p` on
  unix but a BARE cmd `mkdir` on MSVC (which ERRORS on an already-existing dir);
  `QMAKE_COPY_FILE` → make's `$(COPY_FILE)`. `write_file`/`copy_file` act at
  qmake-script time, `QMAKE_POST_LINK` and extra-target commands at build time.
- **Copy/mkdir at build time through the project's `xd_functions.prf` helpers, not a
  hand-rolled `QMAKE_POST_LINK += $$QMAKE_COPY …`.** `xd_functions.prf` is auto-loaded
  (via `default_pre.prf`), so every `.pro`/`.pri` already has: `copyFile(src, dst)` /
  `copyDir(src, dst)` (run BEFORE the build, after qmake exits) and `copyFileLater(src,
  dst = $(DESTDIR))` / `copyDirLater(...)` (run AFTER the link, i.e. on every build) plus
  `makeDir`/`makeDirLater`. They handle the `$(COPY_FILE)`/`$(COPY_DIR)` plumbing, path
  escaping, and post-link chaining for you — reach for them instead of open-coding
  `$$QMAKE_COPY` + `$$shell_path` + `$$escape_expand(\\n\\t)`.
- **`VERSION` defaults SILENTLY to `1.0.0`** when unset — set it explicitly.
- **On Unix, qmake auto-prepends `lib` to a shared-library `TARGET`:** `TARGET =
  foo` → `libfoo.so`/`.dylib`, but `TARGET = libfoo` double-prefixes into
  `liblibfoo.so`. (Windows uses the literal `TARGET.dll`.) — this doubles as a
  PLATFORM naming constraint, so it may also stay noted at the call site.

## Testing

### Copying test fixtures next to the binary (writable `--folder`)

`QFINDTESTDATA` prefers the test binary's own directory (the build tree) over the
source tree. So when a test — or a helper process it launches — needs its fixture
`--folder` to be **writable** (a live config the server rewrites, a dir the test edits
between cases), COPY the fixture data next to the binary in the `.pro`; the `--folder`
then resolves to that writable build-dir copy and the checked-in fixture is never
touched. (The test-side rationale — why writes must stay out of the source tree — lives
in `platforms/qt.md`'s Testing section; this is the `.pro` wiring.)

- **Read-only fixtures:** a `COPIES` entry (`x.files = …`; `x.path = $$OUT_PWD/..`;
  `COPIES += x`). `COPIES` is mtime-gated (skips once the destination is newer) and a
  single entry may **not** mix files and directories — split a `certs/` dir into its own
  entry.
- **A file the run MUTATES** (e.g. `server-config.ini` the server rewrites): force a
  fresh copy on every build so each run starts from the pristine committed copy — use
  `copyFileLater(src, $$OUT_PWD/..)` (post-link, runs each build), NOT a `COPIES` entry
  (which would leave a stale copy) and NOT a hand-rolled `QMAKE_POST_LINK += $$QMAKE_COPY`
  (see the copy-helpers note above). `copyDirLater` does the same for a directory.
- `TARGET = ../tst_foo` lands the binary in `$$OUT_PWD/..`, which is
  `QCoreApplication::applicationDirPath()` — the dir `QFINDTESTDATA` searches — so copy
  destinations use `$$OUT_PWD/..`, not `$$OUT_PWD`.
- `write_file(f, _lines)` into `$$OUT_PWD` (e.g. `test-env.ini`) is fine: the build tree,
  not the source tree.

## Running commands at qmake time

- `system(cmd)` runs a shell command while qmake parses (test form: true on exit 0
  — good for capability probes, e.g. `system(perl -e1 >$$_null 2>&1)`). On a
  Windows host it runs via `cmd.exe`. Avoid depending on a tool being PRESENT
  unless a missing tool is an acceptable "false" (a probe is; a hash is not).
- For a null sink use `NUL` on Windows, `/dev/null` elsewhere, and write it WITHOUT
  a space: `>NUL`, not `> NUL`. Under `cmd.exe` the space is harmless (NUL is a
  device), but the spaced form is a foot-gun if the command ever runs under
  bash-on-Windows (Git Bash/MSYS), where `NUL` is not a device and `> NUL` creates
  a literal, hard-to-delete `NUL` file.
