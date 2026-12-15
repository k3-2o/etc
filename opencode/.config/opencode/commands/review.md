---
description: "review from a fixed point: code vs spec"
argument-hint: "[extra focus or subagents]"
---

Review the diff between HEAD and a fixed point on two axes:

- **Standards**: does the code follow this repo's rules?
- **Spec**: does the code do what the spec asked?

The two fail independently: a change can pass either and fail the other.
$ARGUMENTS

1. Ask for the fixed point unless given (commit, branch, tag, `main`,
   `HEAD~N`). Capture `git diff <fixed>...HEAD` (three-dot, merge-base)
   and `git log <fixed>..HEAD --oneline`. Resolve the point; a bad ref or
   empty diff fails here.
2. Find the spec, in order: issue refs in commit messages (`#123`,
   `Closes #45`); a path I passed; a file under docs/ or specs/
   matching the branch. If none is found, ask me for its path. If I confirm
   there is no spec, skip the Spec axis and say so.
3. Standards axis: load the **write-code** skill, judge the diff against
   it rule by rule. A documented repo standard overrides it. Skip what
   tooling enforces.
4. Spec axis: report what is missing or partial, what the diff adds that
   was not asked for, and what is present but wrong. Quote the spec line
   per finding.
5. Read like a reviewer: hunt bugs (edge cases, broken error handling,
   off-by-ones), read every test line and judge if the tests are
   meaningful, and state what the change does well.
6. Weigh: approve when the change improves code health; never block on
   polish. Facts beat opinion; among valid designs the author's choice
   stands. A design disagreement is a discussion, not a veto, unless it
   worsens code health. Non-blocking polish is tagged `Nit:`; a blocking
   finding MUST name the rule or spec line it breaks.
7. Report under `## Standards` and `## Spec`: cite the rule or spec line,
   quote the hunk, hard violation vs judgement call. Never rank across
   axes. End with findings per axis, worst within each. Report only;
   apply nothing without a pick. On a pick, fixes run through the
   **tdd** skill: stay green.
