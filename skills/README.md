# Skills

## Install

### Codex

Run the installer to link the shared skills into `~/.agents/skills`:

```sh
~/AGENT-tools/skills/codex-install.sh
```

Set `CODEX_SKILLS_DIR` to install into a different skills directory. The
installer preserves existing skills and reports a conflict instead of replacing
one. Start a new Codex session to discover newly installed skills, then invoke a
skill by name, for example `$goal` or `$codex-goal`.
