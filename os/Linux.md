# Linux host quirks

## `chown -h` follows symlinks here; never chown a link

This host's coreutils are the uutils rewrite (`chown --version`
prints `uutils coreutils`). Its `chown -h <user> <link>` exits 0 and
leaves the link's listed owner unchanged, but it follows the link
and re-owns the link's TARGET. A script that creates a link as root
and then tries to hand the link to another user this way silently
changes the owner of the real file or folder behind it instead.

- To get a link owned by another user, create the link as that user
  in the first place, for example
  `su <user> -c "ln -s <target> <link>"`, instead of running chown
  on the link afterwards.
- After any chown that sits near a symlink, check both sides with
  `ls -ld <link>` and `ls -ld <target>` before moving on; the exit
  code alone proves nothing here.
