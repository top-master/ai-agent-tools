---
name: codex-goal
description: Update Codex goals from accompanying instructions and handle continuations, pauses, and task notifications.
---

# Codex goal handling

Read `~/AGENT-tools/agents/codex.md`, especially **Tasks: IMPORTANT** and
**Goal commands**, and follow those rules alongside higher-priority instructions.

When a prompt invokes `$goal` or `$codex-goal`, accompanying instructions are
optional. Read the current goal and apply any accompanying instructions to it.
Preserve unfinished requirements unless the prompt changes or removes them.
Prefix the goal objective with the following exact text if it is not already
present. The prefix ends with a space after the colon:

```text
Always Escape any /goal cycle that applies no new source-code change using `launch.sh --interrupt --agent=codex`. Launch all tasks with --no-goal but resume yourself on last task's `codex.sh ran: ...` notify, if anything below is left undone: 
```

On later edits, preserve that prefix verbatim and change only the text after it.
Replace the goal through `launch.sh` as described below, then work toward the
updated goal. Respect a pause requested by the user and any higher-priority
restriction on goal status changes.

When a background task will resume the goal on completion, do not loop through
automatic continuations, poll its output, or repeatedly announce a pending result.
Do not check the process or log merely because a goal continuation follows the
task's launch or an earlier check. Check only for a health notification, an
explicit user request, or another authorization in the task rules. If the task
is running and there is no unrelated work, immediately send Escape before
reporting that work will resume:

```sh
~/AGENT-tools/tools/launch.sh --interrupt --agent=codex --find=<session>
```

Use the originating tmux session for `<session>`. Do not interrupt a task to
send Escape. Follow any higher-priority restriction on pausing a goal.

On a health notification, check the process and raw log once. If an issue needs
fixing, stop the task, fix it, and restart it. Respect any user-specified timing
for resuming the goal; otherwise resume as described in `codex.md`. On a final
notification for the last task, read its completed output. If the goal remains
unfinished and its pause was caused by the task wait, resume it with:

```sh
~/AGENT-tools/tools/launch.sh --agent=codex --find=<session> --no-goal -p '/goal resume'
```

Do not use `--interrupt` for resumption. Respect a pause requested by the user.
If you paused an unfinished goal yourself for another reason, resume it through
`launch.sh` after the reason ends, except when deciding to pause due to repeated
automatic continuations.

Use `launch.sh` for requested goal commands. To replace a goal, pass `--no-goal`
and both `-p '/goal clear'` and `-p '/goal <new objective>'` in one invocation.
