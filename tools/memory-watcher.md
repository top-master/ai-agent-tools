# memory-watcher.sh

Runs a job and watches the share of RAM in use. Once it reaches the limit, it
stops the job's whole process tree, saves the stack of the process using the
most RAM, and hands Claude Code a prompt about it through `launch.sh`, which
finds or starts the Claude Code session. A job that ends on its own hands
Claude Code its result the same way.

## Usage

```
memory-watcher.sh --path=<program> --id=<id> [--pwd=<dir>]
                  [--limit-percent=<n>] [--session-id=<session-id>]
                  [--claude-option=<option>]... [-- <argument>...]
memory-watcher.sh --help
```

- `--path=<program>`: the job to run, with its arguments after `--`.
  Required.
- `--pwd=<dir>`: the folder the job runs in; the default is the current one.
- `--limit-percent=<n>`: the share of RAM in use, in whole percent, that pauses
  the job; the default is 95. It counts what `MemAvailable` leaves out of
  `MemTotal` in `/proc/meminfo`, checked twice a second.
- `--id=<id>`: passed to `launch.sh` as `--find`, the tmux session Claude Code
  runs, or is to run, in. Required.
- `--session-id=<session-id>`: passed to `launch.sh` as `--resume`, the Claude
  Code session to resume; the default is the `--id` value.
- `--claude-option=<option>`: an option `claude` launches with, such as
  `--dangerously-skip-permissions`; give it once per option.

When it pauses a job, it writes into
`~/.cache/memory-watcher/<id>-<date>-<time>/`:

- `stack.txt`: every thread's stack of the largest process (gdb, else
  `eu-stack`);
- `tree.txt`: the job's processes, with their RAM use (`RSS`, in KB);
- `prompt.txt`: what `launch.sh` types into Claude Code, naming both files.

Every prompt starts with `#: `, then the same base context (the job, its
folder, its run folder), and ends with one line: `Result was, success` (exit
code 0), `Result was, failure` (any other exit code), or `Result was, reaching
<n>% limit after <m> minutes and <s> seconds` (paused). The leading `#: `
opens a task of its own; hence the prompt stays apart from any text the user
was typing when it arrived.

Edge cases:

- Start it from the Claude Code session's project folder: `launch.sh` runs
  there, as `claude --resume` looks the session up by that folder.
- It exits with the job's exit code once the job ends, or with 3 once it paused
  the job. A paused job stays stopped (state `T`) after the watcher exits:
  resume it with `kill -CONT` on each pid of `tree.txt`, or end it.
- Nothing lists a paused job later: no run looks at the run folders of earlier
  runs, and the paused job keeps the RAM it held. Its run folder keeps
  `job.pid`, whose number is also the id of the job's process group, and the
  `control` file, a named pipe that blocks whoever reads it. List the paused
  jobs with:

      for d in ~/.cache/memory-watcher/*/; do
          job_pid=$(cat "$d/job.pid" 2>/dev/null)
          if ps -o stat= -g "$job_pid" 2>/dev/null | grep -q '^T'; then
              echo "$d"
          fi
      done

  End one with `kill -TERM -- -<pid>`, then `kill -CONT -- -<pid>`, using the
  number in its `job.pid`: a stopped process acts on `TERM` only once it runs
  again.
- The job runs in its own session; hence it survives the shell that started
  the watcher. Detach the watcher itself (`setsid nohup ... &`) for the same
  reason.
- The stack works with `ptrace_scope` 1, which lets a process trace only its
  own descendants: the job's parent becomes gdb on the target, and stays its
  ancestor.
- It pauses once per run; a job resumed by hand runs on unwatched.

## Running it from Claude Code

When a long job may run the box short of RAM, an agent runs it through
`memory-watcher.sh` this way:

- Start the watcher detached (`setsid nohup memory-watcher.sh ... > <log> 2>&1
  < /dev/null &`), never as a background task of its own: Claude Code may stop
  its background shells when memory runs short, and a detached watcher and job
  live on through that.
- Then attach ONE background waiter to the watcher's pid (the attach shape of
  `~/AGENT-tools/waiter.md`), which prints the job's summary once the watcher
  ends. When Claude Code stops that waiter, the job still runs; attach a new
  waiter instead of starting the job again.
- Take the watcher's pid from the run folder's `watcher.pgid`
  (`~/.cache/memory-watcher/<id>-<date>-<time>/`), never from `$!`: `$!` names
  `setsid`, which forks the watcher and exits at once, hence a waiter on it
  reports the end right away while the job runs on.
- Start it from the session's project folder, with this session's id as `--id`
  (the name of its transcript, `~/.claude/projects/*/<id>.jsonl`) and the
  options the session runs with as `--claude-option` (such as
  `--dangerously-skip-permissions`); hence `launch.sh` finds or resumes this
  very session when the job pauses.
- Before a rerun, move aside any earlier results the job deletes or overwrites
  as it starts, and say where they went.
- Before starting a watched job, list the paused jobs (see the edge cases
  above), then resume or end each one, and tell the user which.
- A job Claude Code stopped for lack of memory starts again only when the user
  asks; then it starts through `memory-watcher.sh`, detached as above.
- When the watcher pauses a job, read `stack.txt` and `tree.txt` before acting,
  then resume or end the tree as the prompt says; never leave it stopped
  without telling the user.
- To stop a watched job early, end the watcher's process group first, then
  the job's, from the run folder: `kill -TERM -- -$(cat watcher.pgid)`, then
  `kill -TERM -- -$(cat job.pid)`. Ending the job first makes the watcher
  report a failure through `launch.sh`.
