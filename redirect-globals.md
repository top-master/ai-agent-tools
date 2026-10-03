# Creating a project's global-rules redirect

Loaded when a prompt says `redirect to global rule` (or
`redirect to global rules`). It tells you how to give a project a small
`AGENTS.md` that points every future agent at the shared rule base,
instead of copying the rules into the project.

## `redirect to global rule` means: create the redirect `AGENTS.md` below

When a prompt mentions `redirect to global rule`, create a **verbatim
copy** of the code-block content further down as a new `AGENTS.md` file,
placed beside the project's root `.git` folder (the same directory that
holds `.git`, not inside it). "Create" here means write that exact
content to `<project-root>/AGENTS.md`.

The content to copy verbatim:

```
# Agent rules (redirect)

The rules are not kept here. They live in the shared rule base at
`~/AGENT-tools/AGENTS.md` (on Windows 7 and newer the same path reads
`%userProfile%/AGENT-tools/AGENTS.md`, since `~` expands to
`%userProfile%` there).

Read that file first and follow every rule in it, including its two
loader steps: it loads the platform addenda that the `platform:` line
below names (the shared base calls that value `$platformType` and
reads `~/AGENT-tools/platforms/$platformType.md`), and it loads the
host-OS notes from `~/AGENT-tools/os/<OSName>.md` when such a file
exists.

When no `platform:` line ends this file, this folder holds more than
one project and names no platform of its own; each project sub-folder
then has its own `AGENTS.md` with its `platform:` line, and you should
read the closest one on the path down to the file you edit.

This redirect is deliberately kept out of version control (listed in
its repo's `.git/info/exclude`); never stage, commit, or delete it.

platform: <platform-name>
```

## What the created copy may change

The aim is one identical redirect in every project, so the only
per-project difference is which platform addenda it loads.

- Change **only** the `platform: <platform-name>` line; keep every other
  line byte-for-byte as above.
- Fill `<platform-name>` by detecting the project's stack and matching it
  to a file in `~/AGENT-tools/platforms/` (for example a qmake `.pro`
  tree points at `qt`, a `build.gradle` Android app at `android`, a
  `composer.json` Laravel app at `laravel`). Use the base name of the
  matching `platforms/<name>.md`, without the `.md`.
- When the folder holds more than one project (no single stack of its
  own), drop the `platform:` line entirely and let each sub-folder carry
  its own redirect, exactly as the template's own text describes.
- When no `platforms/<name>.md` fits the detected stack, say so instead
  of guessing a name; a wrong platform loads the wrong addenda.

## Keep the created copy out of version control

The redirect is a per-machine pointer at this machine's shared rules, so
it must never enter the project's history.

- Right after creating `<project-root>/AGENTS.md`, add a line reading
  `AGENTS.md` to `<project-root>/.git/info/exclude` (create that file if
  it is missing). That ignores the redirect for this clone without
  touching the tracked `.gitignore`.
- Do not stage, commit, or delete the redirect afterward; it is expected
  to sit there untracked.
