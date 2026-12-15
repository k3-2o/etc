---
description: "Audit codebase architecture"
argument-hint: "[extra focus or subagents]"
---

Find deepening opportunities in the hot spots. Report only; wait for me
to pick. $ARGUMENTS

1. Scope by churn: `git log --oneline -100`. The files that keep changing
   are the hot spots. If I named a module or pain point, focus there and
   skip the churn scan.

2. Understand each candidate before judging it. Read its code, callers,
   tests, and relevant history. Look for:

   - Depth: does the module hide useful behavior or decisions behind its
     interface, or is it mostly a thin wrapper?
   - Pass-through: does it mostly forward calls or data without adding
     meaningful behavior?
   - Deletion test: if the module disappeared, what behavior would callers
     have to take over? Trace and name it; do not guess.
   - Locality: do related decisions and changes live together?
   - Testability: can its behavior be tested without setting up unrelated
     parts of the system?
   - Span: how many responsibilities or parts of the codebase does this
     concern reach across?
   - Dependency inversion: does core behavior rely on implementation
     details that could instead sit behind an interface?

   These are lenses, not a checklist. A claim you cannot fully ground in
   code, callers, tests, or history is not a finding.

3. Present only findings you are ~90% sure of in every way — problem,
   evidence, and fix. No tiers, no "worth exploring", no speculation.
   Each finding:

   - Files: <paths>
   - Problem: <friction and the evidence — callers, churn, what the
     deletion test showed>
   - Fix: <one-line deepening direction, and why it's safe>

   Close the list by explaining why these are the only findings the
   codebase yields. If none hold weight, say so plainly and explain
   why: what in the project's nature or size makes deepening targets
   absent, not just hard to find.

4. End with a top pick and why. Stop; nothing changes until I pick.

5. On a pick, plan the deepening for that module only: the seam, what
   hides behind it, which tests survive. The plan MUST satisfy the
   **write-code** skill; the work runs through the **tdd** skill's
   refactor discipline: stay green, improve structure.

6. When committing an approved refactor, use a commit message that says
   what structural improvement was made and what friction it addresses.
   Document consequential architectural decisions using the repo's
   ADR/architecture-notes convention. If none exists, ask before
   creating a note.
