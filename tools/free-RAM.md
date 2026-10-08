# free-memory.sh

Frees RAM and swap: stops background services (docker, containerd, mariadb,
apache2), kills leftover `php -S` servers, masks systemd's `tmp.mount` (hence
`/tmp` is a folder of the root disk instead of a tmpfs in RAM, from the next
boot on), deletes unused `/tmp` entries (while `/tmp` is a tmpfs, they sit in
RAM), and with `--claude` exits Claude Code itself. It needs root and re-runs
itself through `sudo` when started without it.

## Usage

```
free-memory.sh [--headless] [--claude] [--keep-laravel] [--keep=<pid>]...
free-memory.sh --help
```

Options combine, in any order.

- No option: stop the services, kill the `php -S` servers, mask `tmp.mount`,
  then ask before deleting each unused `/tmp` entry.
- `--headless`: delete every unused `/tmp` entry without asking. Without it and
  without a terminal (a detached run), no entry is asked about; hence none is
  deleted.
- `--claude`: last of all, kill every `claude` process of the calling user
  (`$SUDO_USER` under sudo): SIGTERM, then SIGKILL after 5 seconds for any
  still running. See "Claude" below before using it.
- `--keep-laravel`: leave PHP, MariaDB and MySQL alone: their units, their
  processes and the `php -S` servers.
- `--keep=<pid>`: never kill or stop this process, nor its children, nor the
  unit it is the main process of. For something no option above spares; give
  it once per process.

Edge cases:

- A `/tmp` entry named after the id of a live Claude Code session (its scratch
  and task folders under `/tmp/claude-<uid>/<project>/`) is never deleted, even
  when it sat unchanged for longer than the sweep's ten minutes. A session
  counts as live while a `claude` process runs it: the one its record in
  `~/.claude/sessions/<pid>.json` names, or a `--resume <id>` argument.
- Masking `tmp.mount` takes effect at the next boot; the tmpfs mounted now
  stays until then. Once masked, later runs leave it as it is. `systemctl
  unmask tmp.mount` brings the tmpfs back from the boot after.
- `--keep` takes a process id, not a name; a non-numeric value is an error.
- A unit is spared by `--keep` only when the kept process is its MainPID; a
  kept child of a unit does not keep the whole unit.

## Claude

An agent cannot exit its own Claude Code session, yet the session holds a lot
of RAM (around 400 MB) while it only waits on a long job. To give that RAM to
the job, when the user asks for it, or a rule file sends you here for a job
that needs it:

1. Detach the long job first: whatever takes long but is safe to leave running
   alone (a build, a test run, a long git action such as `gc`). Start it with
   `setsid nohup ... &`, its output to a log file and its exit code to a status
   file (see `~/AGENT-tools/waiter.md`); hence it neither belongs to the
   session's process group nor needs the session to finish. Never detach a job
   that needs answers on a terminal.
   - End that waiter command with `launch.sh` (see `launch.md` beside this
     file), started from the session's project folder. Once the job ends, it
     types the prompt file of step 2 into the session, in the tmux session
     named after the session's id. When the session is gone by then (exited
     in step 3, or stopped by Claude Code itself for lack of memory), it first
     starts the session again in that tmux session. For example:
     `setsid nohup sh -c '<job> > <log> 2>&1; echo $? > <status>;
     ~/AGENT-tools/tools/launch.sh --find <id> --resume <id> --prompt-file
     <prompt> -- <claude option>...' > /dev/null 2>&1 &`, where <id> is the
     session's own id (its transcript is `~/.claude/projects/*/<id>.jsonl`).
   - A job already detached without that ending gets a second detached
     waiter that waits for its process to end (the attach shape of
     `waiter.md`), then runs the same `launch.sh` command.
2. Write that prompt file before the job starts (a job that fails at once runs
   `launch.sh` right away); hence the next session knows the detached job, its
   log and status files, and what comes next. Keep it out of `/tmp`, which
   `free-memory.sh` sweeps. Then point the resume script the user starts the
   session again with (for example `~/resume.sh`) at step 1's `launch.sh`
   command without `--prompt-file`: there Claude Code waits for the user, who
   types only `continue`. The script is the user's; never run it yourself.
3. Then run `free-memory.sh --claude`, detached as well; hence its own run
   survives the session it ends; add `--keep-laravel` or `--keep=<pid>` for
   whatever must stay up. Run it as root from the start, since a detached run
   has no terminal for `sudo` to ask on: `sudo -S` reads the password the user
   gave from stdin, e.g. `printf '%s\n' "$password" | sudo -S setsid nohup
   ~/AGENT-tools/tools/free-memory.sh --claude > ~/free-memory.log 2>&1 &`.
   Never write the password into a file. Keep `sudo`'s stdin the pipe: a `<
   /dev/null` on that line hands `sudo` no password, and the run stops.

A session that `launch.sh` brought back runs the same three steps again
whenever it starts another job that needs the RAM, a rerun of a failed job
included: it does not wait on the new job itself. Write that rule into the
prompt file too (step 2), since the restarted session reads it first.

The kill comes last, after the services and the `/tmp` sweep, since it ends
the session that started the script. Only `claude` processes go; their tool
shells and the jobs detached in step 1 keep running.
