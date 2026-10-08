# fix-network.sh

Lets `git push` keep using the access token written into a remote's URL
(`https://<token>@github.com/<owner>/<repo>`), which git otherwise drops after
it prints `warning: redirecting to ...`, hence it asks for a password.

## Usage

```
fix-network.sh [--install]
fix-network.sh --uninstall
fix-network.sh --check
fix-network.sh --help
```

- `--install` (the default): adds the script to the global git config as a
  credential helper (`credential.helper`), once.
- `--uninstall`: removes that entry again.
- `--check`: run inside a repository; says whether it is installed, and whether
  git gets a user for each remote whose URL carries credentials. It prints no
  secret.
- `--git-credential <operation>`: the helper entry point git calls; not meant
  for use by hand.

## Edge cases

- The token stays only in the remote's URL. The helper answers from the remotes
  of the repository git runs in, by protocol and host (and path, when
  `credential.useHttpPath` makes git send one); with several matching remotes
  and no path, the first one in the config wins.
- A token alone as the user part (`https://<token>@host`) logs in with an empty
  password, as the URL itself does; `https://<user>:<token>@host` gives both.
- Other helpers in `credential.helper` still run first when listed earlier; the
  first helper that answers wins.
- `warning: redirecting to ...` still prints; it is harmless once the helper is
  installed.
