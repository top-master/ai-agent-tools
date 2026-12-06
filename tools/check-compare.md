# Compare conditions before and after a change

Use two plain text files to check whether a change preserves the decisions
that control the affected behavior.

1. Record the base commit and the revision or working tree under review.
   Identify the affected paths, including any code moved into helpers.
2. Read the original code in execution order. Write one source comment per
   condition in `todo/<topic>-before.txt`. State what the condition checks
   and why it matters. Keep one comment per line. Include early exits,
   loop bounds, case branches, failure checks and fallback paths.
3. Trace the revised code from the same entry points. Write its comments
   in `todo/<topic>-after.txt`. Use the same wording for equivalent checks.
   Keep repeated checks separate, even when their expressions match.
4. Compare the files with `diff -u`. Check every difference against the
   source. Verify the operands, branch direction and failure behavior.
   For a new loop, check which decisions run once and which run per item.
5. Restore any unintentionally lost checks. Update the revised list and
   compare again. Explain each remaining difference in the review.
6. Place each revised comment directly above its condition. Preserve
   existing explanations. Verify that every comment matches its check
   and that adding comments leaves the executable code unchanged.

For example, compare the launcher lists from the repository root with

    diff -u todo/launch-conditions-before.txt todo/launch-conditions-after.txt

A difference gives `diff` exit status 1. A higher status means the comparison
failed.
