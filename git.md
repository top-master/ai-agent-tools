# Git rules

Rules for git work: commits, history rewrites, and comparisons. The
shared rule base at `~/AGENT-tools/AGENTS.md` redirects here whenever you
are about to run any git command, so treat everything below as part of
the general rule set (it lands wherever the redirect sits in that file).

## Never shorthand a commit as `C1`/`C2` — name it by its message

Do NOT invent a shorthand to refer to a commit in a response: `C1`, `C2`,
`commit 3`, `the first one`, and the like are forbidden. They carry no
meaning for the reader, who has the log in front of them and not your
private numbering; a tag like `C2` forces them to hunt for what you meant.

- In a plain (non-HTML) response, identify a commit by its MESSAGE, cut to
  80 columns (the first 80 characters of the subject line). That message
  cut is the only allowed handle — never a bare `C<N>` and never a bare
  hash standing in for the message. (A hash may accompany the message cut
  when a later git command needs it, but it does not replace the cut.)
- The ONE exception is an HTML report built per `report-html.md`: there a
  compact `C<N>` label MAY appear, but ONLY when every `C<N>` carries a
  hover tooltip (a `title=` attribute, or equivalent) that reveals that
  commit's FULL message AND its hash. No tooltip means no shorthand — fall
  back to the 80-column message cut instead.

## Initial review

Skip this section if the repo is already once reviewed in this
AI-session.

- A repository with no non-global `user.name` and `user.email` (it
  carries only the global identity, or none at all) must be given a
  repo-local identity of `top-master <top.master.git@gmail.com>` before
  you commit in it:

      git config user.name "top-master"
      git config user.email "top.master.git@gmail.com"

  This puts the operator's identity on the history instead of an
  invented name or a machine default. A repo that already has its own
  non-global `user.name` and `user.email` keeps them — do not overwrite
  a configured identity.

## Git-compare phrasing defaults

- When the user describes a git comparison and names only the far side
  — for example "compare against `token/codex`", "diff with
  `origin/main`", "show what's different from `branch-x`" — treat the
  near side as the repo's current `HEAD`, no matter whether the repo is
  on a named branch, detached, or mid-rebase. Never quietly put `main`,
  `master`, the tracking branch, or any other ref in place of the
  unspoken source.
- When the user gives a source too (`A...B`, `from A to B`, "compare A
  against B"), keep both ends exactly as given. Do not rewrite either
  side to `HEAD`.
- This default holds even when the request has no actual `git` command
  in it. "Show what changed against `token/codex`" becomes
  `git diff HEAD...token/codex` (or the matching log / range command
  for the job), not a comparison based on any other ref.

## A change starts from the user's `HEAD`, never from another commit

Every change you make starts from the commit the repository's `HEAD` points
at, the one the user has checked out. Do not check out, reset to, rebase onto,
apply a patch against, or otherwise build on any other commit, tag, or branch,
unless the user's prompt names that commit as the base.

- A prompt that describes the change alone leaves the base at `HEAD`; it is no
  instruction to move the base.
- When the change fits better on an older commit, say so in the reply and let
  the user decide, instead of writing it there.

## The index holds LF; a file wants CRLF only once checked out

Git keeps every text file with LF line endings in its index. A file that
must use CRLF in the working tree (a Windows console script) gets CRLF on
checkout from a `.gitattributes` rule; that is the wanted state, not a mismatch
to fix. CRLF never goes into the index: it makes no difference once checked
out.

- Give a repository a `.gitattributes` shaped like this, adapting the patterns
  to its files:

      # Detects text for everything, and checks its line endings out the
      # platform's way (CRLF on Windows, LF on macOS and Linux).
      * text=auto

      # Console scripts keep the line endings their shell needs, while git
      # still tracks them line by line, as text.
      *.bat     text eol=crlf
      *.cmd     text eol=crlf
      *.sh      text eol=lf

      # Files that are never text, even when their bytes look like it.
      *.dll     binary
      *.exe     binary
      *.png     binary

- When a file that a `.gitattributes` rule covers sits in the index with CRLF
  (`git ls-files --eol` shows `i/crlf`), store it again with
  `git add --renormalize <path>`; the checkout still gives CRLF where the rule
  asks for it. That command stages, hence it follows "Never stage unless the
  prompt asks for it" below.
- A file whose working copy needs CRLF but that no rule covers gets a rule
  (`*.<ext> text eol=crlf`), rather than a CRLF copy in the index.

## Changes to `~/AGENT-tools` are committed right away, without asking

A change you make in the shared rule base, `~/AGENT-tools` (a rule file, a
tool script, a template), goes into a commit of its own as soon as that change
is done, with no question to the user first. The user may later ask to fold
some of those commits together; until then, each stays as it is.

- This is the one standing exception to "Never stage unless the prompt asks for
  it" below; it covers `~/AGENT-tools` only, never a project repository.
- Every other rule in this file still holds for such a commit: the message
  form, `+0000`, committer equal to author, and no AI trailer.

## Never push unless the user's prompt explicitly asks for it

AI-agents must not push unless a user's prompt explicitly asked for that push
and the prompt's scope has not been negated by a later prompt.

## Prepare history changes outside an active working tree

Apply this section only when the user's prompt explicitly says the
repository's files are in use, whether for a build, test, edit, or other
work. The condition remains active until a later user prompt negates it.
When it applies, copy the Git directory into a separate location and perform
the history changes in that copy. Keep the original index, working files,
refs, and active processes intact while preparing and checking the result.

- Record the original branch tip and tree, and verify the copied repository
  has the objects and configuration it needs. Handle linked worktrees,
  submodules, and object alternates according to their actual layout.
- Import the checked result from the local copy into the original repository.
  A local pull works for a fast-forward when updating the working tree is
  allowed. A rewritten history is not a fast-forward: fetch its objects and
  update the intended ref with the recorded old tip as the expected value.
- When the working tree must remain untouched, do not use a pull, checkout,
  or reset that updates it. Verify the final tree and index against the
  original state before moving the ref, and preserve unrelated refs and tags.
  If the branch changed during preparation, stop and reconcile the new state
  before updating it.

## Never stage unless the prompt asks for it

Leave every change you make unstaged (`git add` and any other command that
moves hunks into the index, such as `git commit -a`, `git add -p`, or a
`commit-amend` of working-tree edits) unless staging is explicitly asked for:

- by the current prompt (a literal `git add`, "stage", "commit", "fold this
  into <commit>", or a fold/amend/rebase that cannot happen without staging);
- or by an earlier prompt of this session whose ask still stands, that is,
  no later prompt negated it ("don't stage", "leave it unstaged", or a
  switch to a workflow where the user stages). The latest instruction wins.

A change that needs to land in a commit, but may not be staged, stays in the
working tree, and the reply names the commit it belongs to, so the user can
stage and fold it. Staged state the user set up stays untouched (see the
Core rules in `AGENTS.md`); this rule is about hunks YOU would add.

## Create no branch unless the prompt asks for one

Create a branch, local or remote, only when the user's prompt explicitly asks
for a new branch: it names the branch to create, or says to create, cut, or
push to a new branch. Otherwise the work stays on the branches that exist.

- Commit on the branch HEAD is on; to keep a point of history, tag it (see
  "Backup tags stay local") instead of branching off it.
- Each command that makes a branch counts: `git branch <name>`,
  `git checkout -b`, `git switch -c`, `git worktree add -b`, and the like.
- A push that names a branch the remote lacks creates it there; hence a push
  goes only to a branch the remote already has (the one the local branch
  tracks, else the remote's branch of the same name). When the remote has
  neither, ask which existing branch to push to; "push the branch" is no ask
  for a new remote branch.

## Git commit messages

This rule-set targets the readability of `git log --oneline` across
hundreds of commits. The subject of every commit is what a future
reader sees in the log without opening the diff, so it has to name
both the area touched and (when useful) the kind of change at a
glance; a generic subject means the reader has to open the diff
every time.

- The prefix is layered. The FIRST word names the AREA or section
  of the project the change touches and is followed by a colon and
  a space. An OPTIONAL second word names the REASON category for
  the change and is also followed by a colon and a space. So the
  full shape of a subject reads either `<area>: <subject text>` or
  `<area>: <reason>: <subject text>`.
- Write the message as a single line, the subject alone, with no body. A body
  is allowed only when at least 6 of the 10 commits before it on HEAD's chain
  carry one, or when a prompt of the session asks for a longer message and no
  later prompt took that back. What a body would explain belongs in the code's
  comments and doc-comments.
  - Check that count before writing every message (a new commit, an amend, a
    fold, a reworded message), and never ask the user which form to use. The
    number of the last 10 commits that carry a body:

        for c in $(git rev-list -10 HEAD); do
            git log -1 --format=%b "$c" | grep -q . && echo body
        done | wc -l

  - Below 6, the message is one line, no matter how long the change list is:
    join the parts with `;` inside that line.
- End the subject line with a single full stop (`.`). The subject
  is a sentence that names the change, so it closes like one, and a
  consistent terminator keeps a truncated or concatenated log line
  unambiguous about where the subject ends. Do not use `?`, `!`, or
  a trailing ellipsis, and do not add a second period after an
  abbreviation that already ends in one.
- Exception: when the finished subject ends with a version
  identifier (e.g. `1.0.16`, `v2.3`), drop the period -- a trailing
  dot reads as part of the version and adds nothing. This exception
  is a check applied only AFTER the subject is written on its own
  terms; it must not affect the message. Never reorder or reword a
  subject so that a version lands at the end just to earn the
  exception -- if the natural subject ends some other way, it takes
  the period.
- The first prefix (area) answers "which part of the project does
  this commit touch?". Look at the diff (`git diff --cached`) and
  pick the project word that best names that area. The set of area
  words is project-specific; the existing log is the source of
  truth for the words this project already uses.
- The second prefix (reason) answers "what kind of change inside
  that area?". It groups commits by intent: a hardening change, a
  pure restructure, a performance tweak, a doc-only update, a
  style normalisation, a test-only change, and so on. The reason
  word is drawn from a small generic vocabulary that is the same
  across projects (think `Security:`, `Refactor:`, `Perf:`,
  `Style:`, `Docs:`, `Tests:`).
- The second prefix is OPTIONAL. Leave it out when it would be
  just another word for the first prefix (the area IS the reason).
  A stack where the second prefix restates the area is worse than
  no second prefix, because it tricks the reader into thinking
  there are two distinct facets when there is only one.
- Cap the stack at TWO prefixes. Three or more crowd the subject
  and the reader loses track of which word is the area and which
  is the reason.
- Do not use action-verb words as a prefix in either slot. Every
  commit changes something, so `Fix:`, `Update:`, `Change:`,
  `Improve:`, `Tweak:` and similar verbs carry no information: the
  reader already knows the commit fixed or changed something
  because the commit exists. Verbs name the action; prefixes name
  the content.
- When a single commit covers two genuinely distinct changes,
  lead with the LOAD-BEARING area (the one whose removal would
  undo the commit's purpose) and use the optional reason slot for
  the kind of that load-bearing change. Mention the secondary
  aspect in a trailing semicolon clause inside the subject. Do
  not invent hybrid prefixes joined by `+` or `/`.
- Place the originating task id (e.g. `CU-...`) at the start of
  the subject, before the prefix stack, so the order is
  `<task-id> <area>: [<reason>: ]<subject text>.`. The id stays
  even when the subject is otherwise self-explanatory, because a
  tracker round-trip later needs it.
- Match the prefix(es) to the actual content of the diff, not the
  user's stated intent at the time. If the diff turned out to
  include more than the intent named (a structural change on top
  of a behaviour change, a doc tweak on top of a wiring change),
  the prefixes name what shipped, not what was originally asked
  for.
- Do not qualify a subject or body with the repository's or
  project's own name (`under <project>`, `(<project>)`,
  `<project>-safe`). Every commit in the repo is already that, so
  the words locate nothing; spend the space on what distinguishes
  this change from its neighbours.
- Adding tests alongside the code they cover is the default, and
  the diff already shows them, so leave `with tests`, `and a test`,
  or `Adds tests` off a feature commit's subject and body. A
  request that happens to ask for tests does not make their
  presence worth a word. Name test work only when the test IS the
  change: a test-only commit (the `Tests:` reason) or one that
  repairs or extends coverage for code it does not otherwise touch.
- Skip hooks (`--no-verify`, `--no-gpg-sign`, etc.) only when the
  user explicitly asks; never silently. A failing hook is a real
  signal about the diff, not noise to bypass.

## Commits are authored by the human operator, never by an AI agent

The author, committer, and any trailer of a commit name the human who
owns the work. An AI agent (Claude, Copilot, or any other assistant)
may write the change, yet it does not sign for it. Recording the agent
as author, as committer, and/or in a `Co-Authored-By` or `Signed-off-by`
trailer puts a name into `git log`, `git blame`, and the shared history
that the operator did not choose and cannot easily strip out later.

- Author and committer stay the operator's configured git identity. Do
  not pass `--author` to name an agent, and do not point `user.name`
  and/or `user.email` at an agent.
- Do not add a `Co-Authored-By:` line for Claude and/or any other
  agent, even when a harness, IDE, or default template offers one.
  Leave the trailer out of the message entirely.
- The same holds when you rewrite history (amend, rebase, filter): keep
  every rewritten commit under the operator's identity, never an
  agent's, and drop any agent trailer a prior commit carried.
- When the operator names a specific author string, use exactly that
  one; otherwise use the identity already configured in the repo.

## Author and committer are the same identity

Every commit names one person, not two: its committer name and email
must equal its author name and email. They drift apart during a rewrite
(amend, rebase, cherry-pick, filter) that keeps the original author but
records the machine's or an automation's identity as committer, which
then shows as a two-name commit and reads as if a second person touched
it. This is the identity half of the rule above; here it is about the
two identities on ONE commit agreeing, not about which person they name.

- Whenever you create or rewrite a commit, set the committer to match
  the author: `%cn`/`%ce` equal to `%an`/`%ae`. The reliable mechanism
  is `git commit-tree` with both `GIT_AUTHOR_*` and `GIT_COMMITTER_*`
  set to the same identity; a plain `git commit --amend` can silently
  keep the repo-configured identity as committer even when you pass
  `GIT_COMMITTER_*`, so always verify `%an|%ae` equals `%cn|%ce`
  afterward.
- Only the NAME and EMAIL must match. The author date and committer
  date may legitimately differ (author date is when the change was
  written; committer date is when it was last committed or rebased);
  do not force those together.

## Checking commits against these rules: HEAD's chain, by command output

The commit rules above bind the effective git-HEAD (the latest commit) and its
parent chain, the commits `git log HEAD` walks. Commits off that chain (another
branch, a dangling pre-rewrite copy) are outside the check.

- Identity (author vs. committer): run exactly `git adog | grep ⚠`. Each printed
  line is a commit whose author and committer differ; no output means none do.
  `adog` walks every ref, so drop a printed commit that is not on HEAD's chain
  (`git merge-base --is-ancestor <hash> HEAD` fails for it).
- When `git config --get alias.adog` prints nothing, first add this line under
  `[alias]` in `~/.gitconfig`, then run the check:

      adog = "!git log --all --decorate --graph --abbrev-commit --color=always --format=format:\"%C(auto)%h%C(reset)%C(auto)%d%C(reset)%x01%an%x01%ae%x01%cn%x01%ce%x01%s\" \"$@\" | awk -F\"\\1\" \"BEGIN{w=\\\"⚠ \\\"} { if (NF>=6) { if (\\$2!=\\$4 || \\$3!=\\$5) printf \\\"%s %s%s\\n\\\", \\$1, w, \\$6; else printf \\\"%s %s\\n\\\", \\$1, \\$6 } else { print } fflush() }\" | less -RFX"

- Agent names and trailers: run
  `git log HEAD | grep -inE 'claude|anthropic|co-authored-by|generated with|copilot|codex|openai|gemini'`
  and judge each printed line.
- Report a rule miss in a commit only when one of these commands printed it,
  and quote the printed line. No output means no finding.

## Always commit in `+0000`

Every git commit's author date and committer date must record the
`+0000` timezone — the operator's home offset — instead of whatever
the host machine happens to be on. A history that mixes `-0400` or
`+0430` with `+0000` reads incoherently in `git log` and breaks
at-a-glance sorting.

Mechanism is based on Git's `commit-date` alias: export both
`GIT_COMMITTER_DATE` and the `--date=` flag from one explicit
`+0000` timestamp, so the committer date stays in sync with the
author date instead of falling back to the system's "now":

    TIME="$(TZ=UTC date "+%Y-%m-%dT%H:%M:%S+0000")"
    GIT_COMMITTER_DATE="$TIME" git commit --date="$TIME" -m "..."

When repairing existing commits (typically after a rebase that
captured the host's timezone) reach for the alias directly —
`git commit-date "<same-instant-in-+0000>"`. Translate the moment,
do not shift the wall clock: `17:14:27-0400` and `21:14:27+0000`
are the same instant.

## Non-interactive `rebase-date` (when `-i` is unavailable)

`rebase-date` is `rebase -i --committer-date-is-author-date -x 'git commit-amend'`
-- an INTERACTIVE rebase, so it cannot run where `git rebase -i` is unavailable (a
non-interactive shell or harness). It does MORE than the flag: the
`--committer-date-is-author-date` flag only re-syncs the committer DATE during each
pick, while the `-x 'git commit-amend'` step re-amends every rewritten commit through
`commit-amend` -> `commit-secure`, which set `GIT_COMMITTER_DATE`, `GIT_COMMITTER_NAME`
and `GIT_COMMITTER_EMAIL` as ENVIRONMENT VARIABLES *before* the `git commit` runs, so
committer identity AND date both end up equal to the author's. That
variable-set-before-the-command is the shared mechanism of every date-keeping alias
(`commit-amend`, `commit-date`, `edit-amend`, `edit-new`): whenever you hand-roll ANY
date-keeping commit, export the `GIT_COMMITTER_*` you mean to pin in the command's own
environment -- passing only `--date=`, or relying only on
`--committer-date-is-author-date`, leaves the committer name/email (and, outside a
rebase, the committer date) on the host's defaults. Reproduce its effect WITHOUT `-i`:

- The effect to preserve is rebase-date's identity/date normalisation: every
  rewritten commit keeps its ORIGINAL author, and its committer name/email/date are
  set equal to that author's (committer == author, committer-date == author-date).
  Achieve it with an `--env-filter` that exports `GIT_COMMITTER_NAME`/`_EMAIL`/
  `_DATE` from the matching `GIT_AUTHOR_*`.
- Apply the actual edit (the "fold") with the matching filter, not by hand-editing a
  rebase todo. A submodule-pin change is an `--index-filter` running
  `git update-index --cacheinfo 160000,<new-sha>,<path>` across the range, so the
  commit that INTRODUCES the gitlink carries the final value and later commits stop
  changing it (verify with `git log -- <path>` / `blame-log <path>`).
- Full form (prefer `git filter-repo` if installed; else `git filter-branch`):

      git filter-branch --force \
        --index-filter 'git ls-files --error-unmatch <path> >/dev/null 2>&1 && \
                        git update-index --cacheinfo 160000,<new-sha>,<path>' \
        --env-filter 'GIT_COMMITTER_NAME="$GIT_AUTHOR_NAME"; \
                      GIT_COMMITTER_EMAIL="$GIT_AUTHOR_EMAIL"; \
                      GIT_COMMITTER_DATE="$GIT_AUTHOR_DATE"; \
                      export GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL GIT_COMMITTER_DATE' \
        <first-rewritten-commit>^..HEAD

- When the fold target IS `HEAD` (no commits after it), skip the rebase: stage the
  edit and `git commit --amend` under the same committer=author env (`commit-amend` /
  `commit-secure` already do this).
- Record the original tip first (`git rev-parse HEAD`); filter-branch also leaves a
  `refs/original/` backup. Keep it LOCAL -- do not force-push a rewrite without the
  operator's explicit go-ahead.

## Folding Limit

This rule-set picks the commit each change folds into when a fold spreads
changes over older commits, and keeps those folds out of commits older than a
limit. It is on by default. A prompt of the session that says `smart fold`
turns it off; a later prompt that says `safe fold` turns it on again, and the
latest of the two wins.

- The limit is the newest version tag on HEAD's chain (a tag whose name
  matches the version-tag pattern under "After a history rewrite, move version
  tags only"), unless the prompt history names another limit; then that one.
- A change to a file folds into the commit that added the file, when that
  commit is newer than the limit.
- When the commit that added the file is the limit or older, the change folds
  into the newest commit after the limit that changed what the change touches:
  the same lines, else the same feature or symbol.
- When no commit after the limit changed it either, the change goes into a new
  commit, never into a commit at or below the limit.
- While the rule-set is off, a change folds into the commit that added the
  file, no matter how old, or into the commit the prompt names.
- A file that git has never tracked has no commit that added it. When a prompt
  asks for it to be folded, it folds into the commit that added the files it
  belongs with (its folder, package, or feature), under the same limit as the
  bullets above. Without such a prompt, it stays out of every existing commit.

## A fold leaves every other commit's changes as they were

A fold moves changes into the commits the folding rules pick, and every other
commit it rewrites keeps applying exactly the changes it applied before. This
holds whether or not the Folding Limit is on.

- A folded change to lines that a commit newer than the fold target added
  folds into that newer commit, never into the older target: with X older than
  Y, and Y adding the lines, the change to those lines lands in Y even when the
  prompt names X.
- After the rewrite, compare each rewritten commit that was not a fold target
  with its copy from before, `git cmp <old> <new>`; each must report no
  differences. A difference means the fold changed what that commit applies:
  move that part of the fold into it, as the bullet above says.
- Also compare the new tip's tree with the old tip's (`git rev-parse
  <old>^{tree}` against `git rev-parse <new>^{tree}`): a fold only moves
  changes between commits, hence the two trees are identical, unless the same
  prompt also asked for a change of its own. Run both checks after every fold,
  and report their results.
- The one exception is a change that fixes what such a commit applied: that
  fix lands in that commit, never in the fold target, and its `git cmp` then
  shows only that fix.

## Match a commit by its message — search from HEAD's parents, not all refs

When you must locate a commit by its MESSAGE rather than its hash -- e.g. to
re-pin a submodule to the new equivalent of an old pinned commit, or to find a
fold/rebase target after a history rewrite -- search only the commits reachable
by walking back from the current `HEAD` (its parent chain), never across every
ref or the loose-object store.

- Search `git log HEAD --grep=...` (or `git rev-list HEAD` filtered by subject),
  NOT `git log --all` and NOT a bare `git cat-file` lookup. `--all` and the
  object store also surface DANGLING duplicates: a rewrite (rebase-date, fold,
  squash) leaves the pre-rewrite copy behind with the SAME message but a
  different, abandoned-lineage tree. Those orphans are never valid targets.
- One message can therefore match several commits at once -- the same logical
  commit across successive rewrites. The live one is the single match that is an
  ANCESTOR of `HEAD`; confirm with `git merge-base --is-ancestor <match> HEAD`
  before use, and treat a match that fails that check as an orphan to drop.
- If the user EXPLICITLY names an anchor commit -- explicit meaning they want it
  used as the anchor and/or guide and/or stand-in for `HEAD` -- walk that
  commit's parents instead: `git log <anchor> --grep=...`, then
  `git merge-base --is-ancestor <match> <anchor>`. Absent such an anchor, the
  anchor IS the current `HEAD`.
- Submodule-pin corollary: a gitlink pointing at a commit no longer an ancestor
  of the submodule's branch is a BROKEN pin. Re-point it to the
  message-equivalent commit that IS an ancestor (found as above). A pin can
  break WITHOUT any edit of yours: an earlier submodule rewrite orphans the old
  SHA. So check whether the pinned SHA was ever an ancestor of the pre-change
  tip before assuming a recent rewrite caused it.
- A hash you noted BEFORE a rewrite is stale the instant that rewrite runs --
  your own rebase / fold / amend / squash included. It still resolves, but now
  names the orphaned pre-rewrite copy (a stray backup), not the live commit. Do
  not carry a SHA captured earlier in the session across your own history
  rewrite and then cite it, fold into it, or reset to it: re-resolve the live
  commit by message (as above) or a `HEAD`-relative ref (`HEAD~2`) and confirm
  with `git log` before acting. Prefer message / `HEAD`-relative references over
  a bare hash whenever a rewrite may sit between capturing it and using it.

## After a history rewrite, move version tags only

A rewrite (fold, amend, rebase, filter) gives each rewritten commit a new
hash, and the tags on the old commits stay where they were. Treat the two
kinds of tag differently:

- **Version tags** (`1.0.4`, `v2.3`, `1.1.1zh`, or a version number behind a
  fixed word such as `upstream-0.686`: names that are a version number) name a
  release of the content. A rewrite that folds into a tagged commit, or into
  one older than it, leaves the tag on the abandoned copy. Leave the tag there,
  and ask the operator under `Still open` (see "Ask about abandoned version
  tags under `Still open`" below). Once the operator says yes, re-point each to
  its rewritten equivalent, found by message on HEAD's chain
  (`git tag -f <tag> <new-sha>`), or to the commit the operator names, and drop
  one whose content was folded into another version.
  - A version number may end in a pre-release suffix (`v5.10.0-rc3`,
    `2.1-beta1`, `1.0.0-alpha.2`), but only one from this list: `alpha`,
    `beta`, `rc`, `pre`, `preview` or `dev`, then an optional `.` and number.
    Any other suffix (`1.0-fix`, `2.3-old`) may be a marker; hence such a name
    is a marker tag.
- **Marker tags** (`new`, `old`, `last`, `tmp`, `good`, `bad`, `backup-1`,
  `before-all`, `prefold-*`, and any other name that is not a version) are the
  operator's bookmarks: they record a point in history as it was, for example
  the known good build before a rewrite. Never move, re-create, or delete one,
  even when the commit it marks was just rewritten and the marker now sits on an
  abandoned copy; that old copy is exactly what it is there to keep. A name like
  `new` or `old` says when it was set, not which version it is; hence it is a
  marker too.
- A script that rewrites history (a filter, a chain of `commit-tree` commits)
  applies the same split: it picks the version tags by a name pattern, such
  as the one below, and never loops over every tag (`git tag`) moving them
  all.

      ^(v?[0-9]+(\.[0-9]+)+[a-z0-9]*(-(alpha|beta|rc|pre|preview|dev)\.?[0-9]*)?|upstream-v?[0-9]+(\.[0-9]+)+)$
- Report which version tags moved (old and new hash). A marker tag left on a
  rewritten commit needs no report.
- With explicit push authorization, push a moved version tag once its commit
  is already on the remote's main branch (the one its `HEAD` names, such
  as `master` or `main`): that history is published, and the tag only follows
  it. Force-push those version tags by name, never every tag, and report each
  one pushed with its old and new hash on the remote. While that commit is not
  on the remote's main branch yet, the tag push waits for the operator's
  go-ahead, together with the branch's own push.

### Ask about abandoned version tags under `Still open`

Every version tag that a rewrite left on an abandoned commit gets one item in
the reply's `Still open` list (see `non-stop.md`). The item repeats in every
later end-of-work reply until the operator answers it. It reads:

    Tag(s) got abandoned by folding past/into the commits:
    <tag> <tag> <subject> <hash>
    Should we move the tags to the new corresponding commits?

- List each abandoned commit on a line of its own, with no indent. Begin the
  line with the tags that name the commit, then the commit's subject, then its
  short hash; hence the first line names no tag.
- Write each tag and each hash in yellow: as inline code in a Markdown reply,
  which the terminal shows highlighted, or as ANSI yellow (`\033[33m`) in plain
  terminal output.
- Show the subject (the commit message's first line) in full. Only a subject
  longer than 225 characters is cut, to its first 225 characters plus `...`.
- A marker tag never gets such an item.

## Backup tags stay local

A tag whose name starts with `backup` (`backup-1`, `backup-<branch>`, and the
like) keeps a point of history on this machine only. Never push one to a
remote, unless the operator names that tag (or asks for the backup tags) to be
pushed.

- Push tags by name (`git push <remote> refs/tags/<tag>`), never with
  `--tags`, `--mirror` or a `refs/tags/*` refspec, which would carry the
  backup tags along.
- Before deleting a local branch the operator asked to remove, keep its tip as
  a local `backup-<branch>` tag, unless a ref already names that commit and
  the operator said none is needed.

## Fix pins

A `<root-module>` (superproject) records a specific `<sub-module>` commit in each
gitlink; rewriting the submodule's history (rebase-date, fold, squash) orphans
the pinned SHAs, so the superproject now points at commits off the submodule's
branch. Audit and repair in two steps.

### Find pin issues

In `<root-module>` repo, see `git blame-log <sub-module>` and then check each
listed commit separately like `git diff $commit~ $commit -- <sub-module>`,
meaning, ensure each commit pins a commit that really is a parent of
`<sub-module>` repo's git-HEAD.

- `blame-log <sub-module>` (or `git log --oneline -- <sub-module>`) lists only the
  superproject commits that CHANGED the gitlink -- those are the only ones that
  can carry a broken pin.
- For each, the pinned SHA is the `+Subproject commit <sha>` line of its diff.
  Confirm it with `cd <sub-module> && git merge-base --is-ancestor <sha> HEAD`; a
  non-ancestor is a broken pin.

### Fix pin issue

For every broken pin, rewrite `<root-module>` with `rebase-date` so each offending
commit points at the live equivalent of its orphaned SHA -- never at a
still-dangling one.

- Map orphan → live by MESSAGE, not hash (see "Match a commit by its message"):
  `cd <sub-module> && git log HEAD --grep=...`, then confirm the match is an
  ancestor of the submodule's `HEAD`. A rewrite-only difference (e.g. one folded
  file) is expected -- sanity-check with `git diff <orphan> <live> --stat`.
- Start `rebase-date <first-broken>^`, marking every gitlink-changing commit
  `edit`. At each stop set the pin directly in the index and keep the date:

      git update-index --cacheinfo 160000,<live-sha>,<sub-module>
      git commit-amend        # committer == author, author-date preserved

- A later gitlink commit will hit `CONFLICT (submodule)` on replay: its recorded
  base SHA no longer matches the pin an earlier stop just rewrote. Resolve it the
  SAME way -- `git update-index --cacheinfo 160000,<live-sha>,<sub-module>` -- then
  `git rebase --continue` (the alias's `-x` still normalises the date).
- The submodule's working tree often shows as `modified (new commits)` and blocks
  the rebase; silence just that path with `-c submodule.<sub-module>.ignore=all`
  (or set/unset the config around the whole operation). Other submodules' unstaged
  diffs are unrelated -- do not stage them into these commits.
- The submodule's own VERSION tags broke the same way; ask about them under
  `Still open`, then re-point each to its live message-equivalent
  (`git tag -f <tag> <live-sha>`) once the operator says yes; leave marker
  tags alone (see "After a history rewrite, move version tags only"). Keep
  every rewrite LOCAL --
  do not force-push without the operator's go-ahead. Where `git rebase -i` is
  unavailable, use the `filter-branch` form under "Non-interactive `rebase-date`".

## Self-contained vs Monolith

A submodule checkout keeps its git data one of two ways. In the
MONOLITH layout the checkout's `.git` is a small FILE —
`gitdir: ../../../../.git/modules/<path>` — pointing back into the
superproject's `.git/modules`. In the SELF-CONTAINED layout the
checkout's `.git` is a real DIRECTORY holding the objects and refs
itself, exactly like a plain clone. Both are valid submodule
checkouts and both satisfy the same gitlink pin; the difference only
matters once something OUTSIDE the superproject has to reach the
checkout.

Prefer self-contained whenever a second repository needs to share
that same checkout — most often through a SYMLINK. A monolith
checkout is only meaningful from inside its own superproject: its
`.git` file resolves relative to that superproject's `.git/modules`,
so follow it from anywhere else and git lands on the wrong or a
missing gitdir. A self-contained checkout carries its own `.git`, so
it resolves correctly no matter which path reaches it, and one
physical copy can then back several repositories.

Using a symlink to share one checkout is a LOCAL working-tree
convenience only; it must NOT change what git tracks. When the prompt
asks for a symlink redirection:

- Make the OWNING repo's submodule self-contained first, then replace
  the other repo's on-disk checkout with a symlink to it. The symlink
  stands in for the checkout on disk, nothing more.
- (a) DO NOT change git's tracked mode. The committed path stays a
  gitlink (mode `160000`); it must never become a symlink blob (mode
  `120000`) or anything else. Git otherwise refuses a symlink where it
  expects a submodule (`expected submodule path ... not to be a
  symbolic link`), so hide the local symlink from git with
  `git update-index --assume-unchanged <path>`: that preserves the
  `160000` gitlink and keeps `git status` clean (an explicit
  `git submodule status` may still complain; plain status does not).
  That bit is a LOCAL index flag, not committed — a fresh clone gets
  the normal submodule and must re-apply the symlink + flag.
- (b) DO NOT change `.gitmodules`. Leave the submodule registered
  exactly as it was; the owning repo keeps the real pin.
- (c) KEEP the path/location the same, unless the user explicitly asks
  to move it.
- Give the symlink a RELATIVE target (`../../<sibling>/path/to/sub`)
  so it survives a move of the whole tree and matches the sibling
  layout the build already assumes; avoid an absolute path tied to
  one checkout location.

Converting a monolith submodule to self-contained (re-clone in
place, then drop the monolith copy):

- Capture the real `origin` URL, then
  `git clone --no-hardlinks <superproject>/.git/modules/<path> <tmp>`
  — a full-copy clone from the LOCAL gitdir keeps every ref and tag
  and needs no network. `--no-hardlinks` is load-bearing: without it
  the clone shares object files with the monolith and deleting the
  monolith can strand it.
- `git -C <tmp> remote set-url origin <url>`, check out the pinned
  commit, swap `<tmp>` into the submodule path, then delete
  `<superproject>/.git/modules/<path>`.
- Leave the superproject's gitlink and `.gitmodules` untouched — the
  standalone checkout at the pinned commit satisfies them. Verify
  with `git submodule status`: a leading space means in-sync, `+`/`-`
  means the checkout drifted from the pin.
