# non-stop.sh

Watches the tmux pane of a Claude Code session, and answers its "Do you want to
proceed?" questions with "Yes" when another Claude, asked with medium effort,
judges the command safe. Every other question stays for the user.

## Usage

```
non-stop.sh --session-id=<session-id> [--pane=<pane>] [--effort=<level>]
            [--interval=<seconds>] [--log=<file>]
non-stop.sh --help
```

- `--session-id=<session-id>`: the Claude Code session to watch (the name of
  its transcript, `~/.claude/projects/*/<session-id>.jsonl`). It finds the tmux
  pane the session runs in, and stops once the session's `claude` ends.
- `--pane=<pane>`: the tmux pane to watch, such as `%3`, in place of the one the
  session runs in. Without `--session-id`, it stops once the pane is gone.
- `--effort=<level>`: the effort of the judging Claude: `low`, `medium` (the
  default), `high`, `xhigh`, or `max`.
- `--interval=<seconds>`: how often it reads the pane; the default is 2.
- `--log=<file>`: where each decision goes; the default is
  `~/.cache/non-stop/<session-id>.log`.

At least one of `--session-id` and `--pane` is required.

## What it answers

- It types nothing until "Do you want to proceed?" shows in the pane, and waits
  a second for the screen to settle.
- It hands the whole box of that question, from its top border down to the
  options (the 30 lines above the question when no border shows), to
  `claude -p --effort <level> --tools ""` as data. The judging Claude has no
  tools, and answers SAFE only for a local, undoable action that it fully
  understands: no push or upload, no deleting outside a build, cache,
  temporary, or scratch output folder (such as a project's `todo/` folder), no
  history rewrite, no `sudo`, no system change.
- On SAFE, it presses the number of the option that reads exactly "Yes", once
  the same question still shows. It never picks "Yes, and don't ask again", nor
  any other option.
- On UNSAFE, on any other answer, or with no plain "Yes" option, it leaves the
  question to the user and asks about it no more until the screen changes.

## Edge cases

- Start it detached, so that it outlives the shells of the session it watches:
  `setsid nohup non-stop.sh --session-id=<id> > /dev/null 2>&1 < /dev/null &`.
- It needs tmux, and a session that runs in a tmux pane; a session outside
  tmux is refused at once.
- Each judgement starts one `claude -p` run, which takes some seconds and uses
  the account's quota.
- The log names each question, the verdict with its reason, and what it
  pressed, one time-stamped line each.
- `CLAUDE_BIN` names the `claude` that judges (a path or a command name).
