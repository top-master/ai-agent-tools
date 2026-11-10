# Agent rules: redirect to the shared rule base

All agent rules for this folder live in the shared rule base at
`~/AGENT-tools/AGENTS.md` (on Windows 7 and newer the same path reads
`%userProfile%/AGENT-tools/AGENTS.md`). Before you plan or change
anything here, read that file and follow it, along with every
companion file it tells you to load (the `platforms/*.md` file for the
active platform, the matching `os/<OSName>.md` file when one exists,
and the topic files it redirects to, such as `double-check.md` and
`split-commits.md`).

This folder holds plain Markdown notes and has no app platform, so no
`platform:` line follows. That sets `$platformType` to the empty
list, and every rule that reads from it becomes a no-op here.

