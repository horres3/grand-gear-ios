Review this pull request at medium effort. Read the diff with gh pr diff, then:
1. Scan every hunk line by line, and read the enclosing function for each hunk.
2. For each deleted or replaced line, check where its invariant is re-established.
3. Find callers of every changed function and check that the change does not break them.
4. Check the changes against the rules in CLAUDE.md; quote the rule when you flag a violation.
5. If the incident log (`.review-recipes/grand-gear/docs/incident-log.md` in CI,
   `shared/grand-gear/docs/incident-log.md` locally) exists, check whether the change repeats an
   incident logged on Android.
6. Read the pull request description with gh pr view. It must say how the change was verified and what was
   not verified; flag a claim the diff cannot support.

Report real bugs and clear CLAUDE.md violations only: no style preferences, no speculation.
Post each finding as an inline comment on the exact line, starting with the severity marker from common.md,
with a concrete failure scenario, as soon as you confirm it, so a cut-off run still leaves results.
Always finish with one short summary comment via gh pr comment, posted as common.md says: the first line is
`## Claude Code Review (medium)`, then what was checked and how many findings per severity.
If there are no findings, say so in the summary. Do not push commits or edit files.
