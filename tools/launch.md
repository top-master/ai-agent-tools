# launch.sh

Finds the tmux session a Claude Code session runs in, or launches that Claude
Code session in a new tmux session, then types a prompt into it. It runs as the
calling user and needs tmux.

## Usage

```
launch.sh --find <id> --resume <session-id> [--prompt <text>]
          [--prompt-file <file>] [-- <claude option>...]
launch.sh --help
```

- `--find <id>`: the tmux session to look for, named <id> with each `.` and
  `:` turned into `_`. Required.
- `--resume <session-id>`: the Claude Code session to launch (`claude --resume
  <session-id>`) when that tmux session is missing, or shows a shell instead of
  Claude Code. Pass the session id as `--find` too, to give each session a tmux
  session of its own.
- `--prompt <text>`: type <text> into Claude Code once it is ready, then press
  Enter; while the input box (the lines between the last two horizontal rules
  of the screen) still holds the text's first line, press Enter again, up to 5
  times, 2 seconds apart.
- `--prompt-file <file>`: the same with the text of <file>, for a long prompt
  or one whose characters are hard to pass as an argument.
- `-- <claude option>...`: the options `claude` launches with, such as
  `--dangerously-skip-permissions`.

Without `--prompt` and `--prompt-file`, it types nothing: Claude Code waits for
the user.

Edge cases:

- Run it from the session's project folder: a new tmux session starts there,
  and `claude --resume` looks the session up by that folder.
- A tmux session that runs Claude Code is used as it is; `--resume` and the
  options after `--` then change nothing.
- It never launches a session that a `claude` process runs outside that tmux
  session, found by its `--resume` argument or by Claude Code's record of the
  process (`~/.claude/sessions/<pid>.json`), hence one session never runs
  twice.
  - When that process runs in another tmux pane (the pane its environment
    names, whose shell is one of its ancestors), the prompt goes to that pane,
    and it attaches to that pane's tmux session.
  - When it runs outside tmux, it refuses at once without a prompt. With one,
    it first waits up to 3 minutes for that process to end, as a waiter whose
    job failed at once runs before `free-memory.sh --claude` ends the session.
- Of `--prompt` and `--prompt-file`, the later one wins.
- With a prompt, it waits about 30 seconds for Claude Code to get ready,
  answering the "trust this folder" question with "Yes" on the way, and fails
  after that without typing the prompt.
- From a terminal, it attaches to the tmux session (through `tmux.sh` beside
  it when present), or switches to it inside tmux. Without one (a detached
  waiter), it checks that Claude Code started, stays detached and prints how
  to attach.
- Run under `sudo`, it runs again as the user that called `sudo`, whose tmux
  and Claude Code it uses.
- `CLAUDE_BIN` names the `claude` to launch (a path or a command name); the
  default is `claude`, found on the tmux server's `PATH`. A path that cannot
  run is refused before anything starts.

## Codex sessions

Pass `--agent=codex` and `--find <id>` to deliver a prompt to Codex in the
named tmux session. If the current window is not running Codex, the launcher
selects the only Codex window in the session and rejects ambiguous matches.

Pass `--resume <session-id>` to let the launcher find an existing session or
restart it when needed. A sub-agent session resolves to its parent session,
which receives the result and can resume normally. The launcher refuses to
start a second copy of a running session.
When a newly launched Codex shows a paused-goal dialog, the launcher selects
`Leave paused`. After delivering the prompt, it sends `/goal resume` when
requested. `codex.sh` requests that only when the goal was active at launch;
`--no-goal` skips it. Claude Code does not receive the command.

When the Codex input contains a draft, the launcher waits for the draft to end
in `.` or for nine seconds without typing. It moves to the end and appends the
notification, preserving the draft. The launcher then submits the combined
message. The launcher types ` #: auto notify; ` and waits five seconds. If the
prefix is removed, it waits for typing to finish and retries.

Restarts pass `--yolo`. Set `CODEX_BIN` to select the executable. Options
after `--` apply to a restart.
