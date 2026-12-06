Review this pull request at high effort. Review for recall: catch every real bug a careful reviewer
would catch in one sitting. Err on the side of surfacing, but every finding needs a nameable failure scenario.

Get the diff with gh pr diff and the description with gh pr view. Do not push commits or edit files.

## Find candidates

Run these eight angles one after another yourself, in this one session. Each gives up to 6 candidates,
each with file, line, a one-line summary and a concrete failure scenario.

A. Line-by-line scan. Read every hunk, then read the enclosing function of each hunk with Read. Bugs in
   unchanged lines of a touched function are in scope. For every line ask what input, state, timing or
   platform makes it wrong: inverted or wrong conditions, off-by-one, a force unwrap or an unchecked index,
   a Swift trap where Kotlin does not trap (integer overflow, `Int` of a NaN or of an infinity), arithmetic
   in `GrandGearSim` reordered against the Kotlin original, wrong-variable copy-paste, swallowed errors,
   CGFloat and Double mixups, state that survives a screen change or a trip to the background, a touch that
   reaches a view under a cover or a screen that did not get the touch down.
B. Removed behavior. For every deleted or replaced line, name the invariant it enforced and find where the
   new code re-establishes it. If you cannot find it, that is a candidate.
C. Cross-file tracer. For each changed function, find its callers with Grep and check that the change
   does not break any call site: a new precondition, a changed return value, an ordering dependency.
D. Reuse. New code that re-implements something the codebase already has. Name the existing helper.
E. Simplification. Redundant or derivable state, copy-paste with slight variation, dead code. Name the
   simpler form.
F. Efficiency. Wasted work the change adds, above all allocations and model runs inside a SwiftUI `body`,
   a `Canvas` or `TimelineView` closure or a SpriteKit `update` that run every frame, and blocking work at
   startup.
G. Altitude. Does the change fix the root cause at the right depth, or patch a symptom with a special case
   on shared code? Name the more general change.
H. Conventions. Read CLAUDE.md in the repo root and in every parent folder of a changed file. Flag only a
   clear violation, and quote the rule and the exact line that breaks it. Also read the incident log
   (`.review-recipes/grand-gear/docs/incident-log.md` in CI, `shared/grand-gear/docs/incident-log.md`
   locally) if it exists, and check whether the change repeats an incident logged on Android. Also read
   the pull request
   description: it must say how the change was verified and what was not verified. Flag a description that
   claims a check the diff cannot support, or that leaves out an obvious unverified risk.

Pass every candidate that has a nameable failure scenario through. Dropping half-believed candidates is the
main cause of misses.

## Report

1. Merge duplicates of the same defect at the same place. Do not run extra verification passes.
2. Rank by severity. Correctness bugs outrank cleanup, altitude and conventions findings.
3. Keep at most 10 findings. Aim for at least 5 when that many genuine ones exist, and never invent any.
4. Post each kept finding as an inline comment on the exact line. Start the comment with the severity
   marker from common.md and the angle in brackets, for example `🟡 HIGH [correctness]:`, then the defect,
   then the concrete failure scenario.
   Post findings as soon as you have confirmed them, so a cut-off run still leaves results.
5. Always finish with one summary comment via gh pr comment, posted as common.md says: the first line is
   `## Claude Code Review (high)`, then the angles you ran, the number of findings per severity and the one
   or two most severe, or a statement that nothing was found.
