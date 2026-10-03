# Splitting one feature-listing commit into per-feature commits

## Original prompt (unchanged)

See the current latest git-commit's message; each is a separate feature. Do §git reset --soft 8472b65§ and after that pull each of the listed features related changes into a separate git-commit, so that instead one huge git message we have 4 separate commits (each with the verbatim portion of the original git-message that's related to that commit's changes, just split into separate commits).

## Where the removal must happen — rule for splitting a commit

When a single `git diff` hunk bundles changes that belong to different
feature topics in the original commit message — for example the
typical case where a call site is replaced in feature A and the
now-unused helper is deleted in the same hunk — the removal of the
helper belongs in **the same commit that removed the last caller**, not
in some later catch-all commit.

Practically:

- For every method/field/import deletion that appears in the diff,
  find the commit that turned the last caller into a non-caller (or
  removed it entirely). That is the commit where the deletion lives.
- A deletion that "rides along" in a later commit because the diff
  hunk happened to span across topic boundaries is a split mistake.
  If the next feature can no longer reference the symbol, but the
  helper itself is still present in the tree after the split, the
  intermediate state contains dead code that the next commit cleans
  up — and the dead-code window is exactly the slice of history a
  bisect/blame can land in.
- Concretely for this session's slip: `Props.toObfuscatedId(...)`
  was replaced by `props.profile.getIdSecure()` in the Security
  commit, and `Props.toObfuscatedId` itself was deleted in the same
  Security commit. The two private helpers it transitively called —
  `obfuscateId` and `obfuscateIdUnlocked` — became dead code from
  the same Security commit onward, but their bodies survived into the
  next two commits because the diff hunk that deleted them also
  carried a one-line `failRequest(..., true)` → `failRequest(..., )`
  Debug-topic change. The default "whole-hunk-goes-to-Debug" picked
  the wrong destination. Correct destination: Security, alongside
  the caller's removal.

### How to detect this before committing

1. After tentatively assigning every hunk to a feature, scan each
   feature's patch for **deletions of named symbols** (methods, fields,
   imports, constants, types).
2. For each such deletion, grep the previous feature commits and the
   working tree for *callers* of the deleted symbol. If the only
   remaining caller(s) are inside an *earlier* feature's diff, the
   deletion belongs in that earlier feature's commit, not in this one.
3. When a single diff hunk straddles two features (one tiny edit plus
   a large delete in different topics), split it into two sub-hunks at
   hunk-header granularity rather than dumping the whole hunk into one
   side. Either:
   - Construct the two sub-hunks by hand and `git apply --cached` each
     to the appropriate commit, or
   - Use `git rebase -i <base>` with `edit` on the earlier-feature
     commit, perform the missing deletion in the working tree there,
     `git commit --amend --no-edit`, then `git rebase --continue` and
     let git's 3-way merge silently absorb the duplicate delete that
     remains in the later commit's patch.

### Verification step before declaring "split done"

After the four (or N) commits land:

- `git diff HEAD <original-single-commit>` must be empty — the final
  tree is identical to what the single combined commit produced.
- For every intermediate commit, the build still compiles. (Dead
  code is allowed in intermediate commits, but unresolved symbols
  are not.)
- For every deletion in a commit, the commit message topic actually
  matches the deleted symbol's purpose. A `Debug:` commit that
  deletes a `Security:`-topic helper is a sign the split misplaced
  the deletion.
