# Flutter platform rules

These rules add to the general rules for a project whose redirect sets
`platform: flutter`. They land at the bottom of the rule set, after every
general rule.

## Which `pubspec.lock` is committed, and which stays local

A Flutter project here is kept runnable on two Flutter toolchains at once, so
its `pubspec.lock` cannot be one shared file: each toolchain resolves its own
package versions. This rule fixes which lock enters git history and which one
stays only on your machine.

- The lock that gets committed is the one **Flutter 3.44.4** produces. Before
  you stage and commit, run that toolchain's `flutter pub get` so the
  `pubspec.lock` on disk is the 3.44.4 resolution.
- Exception: if the project root's `README.md` names an even newer Flutter
  version, use THAT version's `flutter pub get` output as the committed lock
  instead. The newest version named there wins; 3.44.4 is only the floor when
  `README.md` names nothing newer.
- The lock kept for day-to-day local work and tests is the one **Flutter
  3.19.6** produces. It never enters git history.

## Steps to take around every commit of a Flutter project

Do these in order each time you git-commit this project:

1. Put the committed lock on disk: run the `flutter pub get` of Flutter 3.44.4
   (or of the newer version named in `README.md`) so `pubspec.lock` holds that
   resolution.
2. Stage and commit. Write the commit message by the `Git commit messages`
   rule in `git.md` (the `<area>: [<reason>: ]<subject text>`
   shape); do not use dash-separated words for the message. Do NOT name the
   older SDK version, or the fact that it is still supported, anywhere in the
   message; describe the change in neutral terms (for example, a wider SDK
   range), the same way branch names must stay quiet about it. The 3.44.4 (or
   newer) lock is what enters history.
3. After the commit, put the local lock back: run Flutter 3.19.6's
   `flutter pub get` so `pubspec.lock` on disk is the 3.19.6 resolution again
   and local runs and tests keep working.
4. Tell git to stop watching the lock, so the restored 3.19.6 version does not
   show as a change and is never committed by accident:

       git ignore pubspec.lock

   `git ignore` is a custom git alias on this machine. Under the hood it runs:

       git update-index --assume-unchanged pubspec.lock

   If the `git ignore` alias is not set up on the machine, run that raw
   `git update-index --assume-unchanged pubspec.lock` command directly instead.

- To make git watch the lock again later (to undo step 4), the raw command is
  `git update-index --no-assume-unchanged pubspec.lock`.
