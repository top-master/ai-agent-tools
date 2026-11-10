# free-disk.sh

Frees disk space: logs, caches, old kernels and Claude Code versions, build
output, and on request whole toolsets (PHP, Rust). Most actions need root (see
"Root" below); the paths under a home folder are those of the user who ran
`sudo`.

## Usage

```
free-disk.sh [--only] [--[no-]<action>]... [--sudo[=<password>]|--no-sudo]
free-disk.sh --help
```

Each action has an `--<action>` and a `--no-<action>` option.

| Action | Default | Frees |
| --- | --- | --- |
| `--journal` | on | caps systemd's journal at 10 MB, and removes the \
  logs that exist (see below) |
| `--apt` | on | apt's package cache (`/var/cache/apt`) |
| `--kernels` | on | every kernel but the running one and the newest, and \
  the module folders no package owns |
| `--firmware` | on in a virtual machine | `linux-firmware`, which a \
  virtual machine does not use |
| `--claude` | on | the Claude Code versions that neither \
  `~/.local/bin/claude` names nor a process uses |
| `--codex` | on | the Codex releases that neither a package's `current` \
  link names nor a process uses, and Codex's caches no process holds open |
| `--tmp` | on | the user's entries of `/tmp` that no process uses, \
  unchanged for an hour and holding no socket |
| `--rustup` | on | rustup's downloads, temporary files and the \
  toolchains' documentation; Rust keeps working |
| `--rust` | off | Rust itself: `~/.rustup` and `~/.cargo` |
| `--fil-c` (alias `--filc`) | on | Fil-C-Light's build folders \
  (`~/projects/build/filc-light`, `-aarch64`, and their links) and its \
  compiler sources checkout (`3rd-party/fil-c-llvm`, with its git folder) |
| `--vpn` | on | the intermediate Rust build output of vpnbackend's xray \
  engine, through its `xray/clear-cache.sh` |
| `--php` | off | PHP's packages; PHP stops working |

- `--only` turns every action off, wherever it stands; then only the actions
  the other options name run. `--only --php` purges PHP alone, and `--only
  --journal --php` does both.
- Otherwise a later option overrides an earlier one.

Root:

- `--sudo` (the default): when not run as root, it re-runs itself through
  `sudo`, which asks for the password once for all actions.
- `--sudo=<password>`: the same, with `sudo -S` given `<password>` instead of
  asking. The password is not passed on to the run as root.
- `--no-sudo`: runs as the user; the actions that need root (`--journal`,
  `--apt`, `--kernels`, `--firmware`, `--php`) are skipped, and say so.

## Edge cases

- Journald splits its files by user, not by program, and its size limits apply
  to the whole journal; hence the 10 MB cap holds for the whole journal, and
  each program stays within it too. The logs it removes are the archived
  journal files, the rotated files under `/var/log` (`*.gz`, `*.xz`, `*.zst`,
  `*.old`, `*.1`, ...), and the content of every other file there, which is
  emptied rather than deleted, as programs keep those files open.
- `--fil-c` keeps a git checkout that holds changes not committed or commits on
  no remote branch, and says so. The emptied `3rd-party/fil-c-llvm` folder is
  made again, as git expects a submodule folder there.
- Without the removed build folders, the next Fil-C-Light build starts from its
  prebuilt toolchain again, and without `3rd-party/fil-c-llvm` a
  `--nightly`, `--cosmo` or `--publish-git` run needs `git submodule update
  --init 3rd-party/fil-c-llvm` first.
- A process uses a path when it runs the program there, works in that folder,
  or holds open or maps a file under it. As root the script sees every
  process; with `--no-sudo` only the user's own.
- `--codex` keeps `~/.codex/auth.json` (the login), the sessions and the rest
  of `~/.codex`. It skips a package whose `install.lock` an update holds.
  Codex fetches the removed caches again when it needs them.
- `--tmp` always keeps the hidden entries, the `systemd-private-*` folders,
  `snap-private-tmp`, and the runtime folders of tools that may expect them
  while they run (`claude-*`, `cc-*`, `codex-*`, `dbus-*`, `tmux-*`, `ssh-*`,
  `runtime-*`). It leaves the entries of other users alone.
- It prints the free space of `/` before and after.
- `--sudo=<password>` shows the password in the process list while the script
  starts, and in the shell's history.
