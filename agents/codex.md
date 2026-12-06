# Codex rules

## Read every rule file without truncation

Read this file and every rule file it loads in full before relying on their
rules. When tool output is truncated, read the missing text in smaller,
overlapping ranges and verify that the ranges cover the entire file. Do not
act on a partial read.

For example, get the line count with `wc -l ~/AGENT-tools/AGENTS.md`, then
read one range per tool call:

    sed -n '1,100p' ~/AGENT-tools/AGENTS.md

Continue with `95,194p`, `189,288p`, and overlapping ranges through the last
line. If a range is truncated, split it into smaller ranges and read each one.

## Sub-agents

- Use `GPT-6-Luna` for every sub-agent, whether its task is a test or ordinary
  work. When the user explicitly requests another model for a request, use
  that model only for sub-agents working on that request.
- Sub-agents must not reason about or devise solutions. They may perform the
  work their prompt explicitly assigns; report issues that require a solution
  to the parent agent.
- These rules apply when a sub-agent is used. They do not require delegation.

## Tasks: IMPORTANT

Run every task that may outlast the command timeout, and every task the user
asks to run in the background, through `~/AGENT-tools/tools/codex.sh`. The
script starts the job detached and calls `launch.sh` to type its result into
the originating Codex window. It does not monitor memory.

- Start the task once, from the Codex session's project directory. Pass the
  executable with `--path=`, its working directory with `--pwd=` when needed,
  and its arguments after `--`. The script uses the current tmux session by
  default; pass `--find=<tmux-session>` to select one explicitly.
- Pass `--duration=<seconds>` to schedule recurring health notifications.
  Estimate the duration from previous runs and add five minutes of grace.
  When no previous duration is known, use 900 seconds. A `Check health of:`
  notification requests one process and raw-log check. It is not a final result. Stop
  the task when an issue requires a fix, then restart it after fixing the issue.
  On receiving a health notification, resume the goal as described in
  [Goal commands](#goal-commands). When the user has specified a later event
  for resumption, or another running task is known to resume the goal on
  completion, decide whether a separate resume is necessary and respect the
  user's specified timing.
- When a resumed session needs specific startup options, pass each one as
  `--codex-option=<option>`; the script forwards them only if a restart is
  needed. `--session-id=<id>` selects the session to resume; it defaults to
  `CODEX_THREAD_ID` when available.
- Do not track the task through a tool session, a waiter, a log poll, a PID
  poll, or another monitor. Do not rerun it because a tool call timed out or a
  completion message has not arrived. While the task runs, do not inspect,
  edit, test, or otherwise work on its objective or related components. Work
  only on requests genuinely unrelated to the task. When no such request
  remains, end the turn and let the result typed into the window restart the
  work.
- When the user explicitly requests a task check or a goal resumes through
  `/goal resume`, check the task process and read its raw log once for that
  request. One request authorizes both checks. When a result is needed and
  independent evidence establishes that the process has ended and will not
  add to its output, read the completed result once without a user request.
  Do not poll to establish that evidence. An automatic goal continuation
  permits only the single check described below. If the process has ended,
  use the result to continue the task.
- Do not check a task merely because an automatic goal continuation follows
  its launch. Use the scheduled `--duration` health notification to check it
  when the expected duration has passed.
- Do not repeatedly announce that a result is pending or that you are waiting.
  A goal continuation with no new result is not a reason to repeat that update,
  start another wait, or restart the task.
- Do not loop through automatic goal continuations while a task will resume
  the goal when it finishes. Check that task's process and raw log once, then
  stop checking until a new health notification, final result, or explicit
  user request authorizes another check. When an automatic continuation finds
  the task still running and no unrelated work remains, immediately use
  [launch.sh](../tools/launch.sh) with `--interrupt --agent=codex` and the
  session's `--find` value to send Escape to Codex. Do this before saying
  that work will continue when the result arrives.
- Read the job's completed output after the typed result arrives or during an
  explicitly authorized check. By default
  `codex.sh` saves it in its private run folder; `--log=<file>` selects another
  output file. When the job writes its own log, follow the path it reports.
- Use this workflow for jobs that may run short of memory too. Do not start a
  memory watcher for them: this workflow does not inspect or pause for RAM.
- Outside tmux, pass `--find=<tmux-session>` to identify the destination.

## Goal commands

When the user asks for an action on `/goal`, use [launch.sh](../tools/launch.sh)
to send the requested command to the Codex session.

When replacing a goal, use one `launch.sh` invocation with
`-p "/goal clear" -p "/goal <new objective>"`. Pass `--no-goal` to avoid
resuming a goal while replacing it.

When you pause an unfinished goal yourself, resume it through `launch.sh`
after the reason for the pause ends, unless you are now deciding to pause it
because automatic continuations are repeating. Respect a pause requested by
the user.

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

## Apply the user's prompt to all applicable sites

Apply the user's prompt to other applicable sites as well, not only the
example the user names.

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

Never remove an `IMPORTANT:` comment or a check that it explains.

Place a comment that explains the whole check above the check. Keep it
there when adding a condition. Place a comment about a single operand
directly above that operand, even inside a multiline expression.

Keep a variable declaration where it is whenever the fix works there.
If the initializer needs a change, edit it in place. If it remains valid,
preserve it and adjust the surrounding checks. Avoid placeholder values
followed by a second assignment.

When changing a tool in the global `~/AGENT-tools` repository, keep its
interfaces general for other projects. Do not name options or hard-code
behavior for one project's fixture when a reusable option can express it.

Test-specific cheating is a branch or exception that makes a particular test
case pass while the normal logic runs for other cases. Look for early returns,
aborted functions or tasks, and skipped work triggered by the specific input
or by a result that would conflict with the test's expectation.

Do not add that special treatment. Returning or aborting work that normally
would run specifically for a test case is cheating, as wrong as implementing
a sum by writing `if (a == 2 && b == 3) return 5;` for a test that adds 2
and 3. Find and fix the underlying logic instead.

When a loop's attempt limit is needed more than once, store it in a constant
instead of hard-coding the number in multiple places.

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

## Git

Do not ignore an issue because the affected code is staged. Fix it in the
working tree while preserving the staged changes.

## Folding dependent commits

Do not create an isolated checkout or worktree for a fold. Perform the fold
in the existing repository. Git retains committed changes, and a fold of
commits does not include untracked files. Preserve existing staged, unstaged,
and untracked work while rewriting history.

Run Git fold commands manually and handle their results and conflicts
directly. Do not generate Python or other scripts to perform a fold.

Before a fold, read the folding rules in [git.md](../git.md) and choose
where each change belongs. A boundary named as "after" identifies the
range to fold. It does not by itself name the destination commit.

Place a folded change in the commit that introduces its dependency. If a
later commit conflicts with an independent folded change, continue the fold
and resolve that conflict when replaying the later commit. Record pending
merges in `~/AGENT-tools/todo/merge/<session-id>.md`.

When the user authorizes folding related dependent commits into an earlier
commit, move their combined changes into that commit and remove any commits
the fold makes redundant. The preservation rule in [git.md](../git.md) keeps
unrelated commits and the final tree intact; it does not require retaining a
commit whose changes the user authorized moving.

Only slightly related variables should share a one-line declaration, such as a
shell `local` or a Visual Basic `Dim` declaration. Group related variables on
one line when they fit. of course, this does not apply to langauges that
support delaration later in function and/or method.
