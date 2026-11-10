# Codex rules

## A Markdown rule file mention loads its rules

When the user mentions a Markdown file under `~/AGENT-tools/`, treat the
mention as a command to load that file's rules before acting on the message.
This applies to questions and corrections as well as explicit requests, and
to bare filenames as well as paths. Resolve bare filenames using
`AGENTS.md`'s Markdown mention lookup. Read each matching rule file in full,
follow its rule-file redirects, and apply its rules to the relevant work.

A mention that identifies a Markdown file outside `~/AGENT-tools/` does
not load rules through this instruction, even if a file in the shared rule
base has the same name.

## Builds and tests

Codex agents must not build or test. The user runs all builds and tests.
Do not run them directly, through another tool, or by delegating them.
Read existing build and test results when they are available.

Do not stop or block a `/goal` merely because builds or tests were not run.
Continue the work the goal requires without waiting for the user to run them.

## Testing

A test runs in isolation when its setup selects one rule or component, or
otherwise excludes collaborators that normally run with it. Read the setup,
selection, and assertions to identify what the test actually exercises.

Do not treat that isolation as a mistake merely because the other rules or
components do not run. Investigate the failing behavior and find its root
cause before changing an expectation or the test's scope.

## Coding


Test-specific cheating is a branch or exception that makes a particular test
case pass while the normal logic runs for other cases. Look for early returns,
aborted functions or tasks, and skipped work triggered by the specific input
or by a result that would conflict with the test's expectation.

Do not add that special treatment. Returning or aborting work that normally
would run specifically for a test case is cheating, as wrong as implementing
a sum by writing `if (a == 2 && b == 3) return 5;` for a test that adds 2
and 3. Find and fix the underlying logic instead.

## Search

Use `rg` to search logs, including the requested surrounding lines. For the
formatter test log, this command finds every `FAIL` and ten lines of context:

```sh
rg -n -C 10 'FAIL' /home/dev/projects/build/xd-static/src/tools/format/logs/tests/_home_dev_projects_xd_tests_auto_tools_format_rules_rules_pro/05-tests.log
```

## Qt and/or XD

Use Qt or XD logging and I/O APIs instead of C stdio functions such as
`std::fprintf`. For test diagnostics, print long output in separate lines so
that the test logger preserves the complete comparison.

Use a deferred block for scope-exit work instead of `qScopeGuard()`.
In projects that use Qt or XD, write `defer { /* cleanup here */ };`.
In XD's own sources, use the same block syntax with `Q_DEFER`:
`Q_DEFER { /* cleanup here */ };`.

Keep a mutex as a direct member when its lifetime belongs to its owner.
This avoids a separate heap allocation and makes the mutex's lifetime clear;
if the owner must be copyable, implement copying with appropriate locking.

Use a named struct for a record whose fields have distinct meanings. Named
fields make the record easier to read than `QPair`'s `first` and `second`.

When a hash lookup has another condition on the found entry, check the
iterator against the end first, then check the entry in a nested `if`.
Access the entry through the validated iterator. The two checks make the
iterator's validity clear at the point of access.

## C++

Remove an empty default constructor when the compiler can supply it. When
another constructor prevents implicit default construction and callers need
it, define the empty constructor inline. This keeps the class constructible
without an unnecessary out-of-line function.

At low effort, double-check each added piece of logic to confirm that it is
necessary for the requested behavior; remove logic that has no effect or no
caller. Do not add code just to make a change look complete.
