---
name: implement
description: "Implement a change from an agreed design."
---

# Implement an Agreed Change

Use this when I ask you to implement a change we’ve already worked through together or documented. The agreement can be in chat, a design note, requirements, or behavioral scenarios.

## 1. Recover the agreement

Read the relevant discussion and artifacts. Identify the intended outcome, decisions, constraints, and unresolved questions. Treat agreed decisions as boundaries, not suggestions.

## 2. Resolve blockers

Ask me about open questions that affect correctness or architecture. Don’t reopen settled decisions or silently make consequential ones. If the design exists only in our conversation, use that; don’t create a document just to satisfy this process.

## 3. Implement

Turn the agreed behavior into a working test list. Follow the **tdd** skill for the test-first loop and **write-code** while coding. Work one slice at a time. Don’t add behavior the agreement doesn’t call for. Keep tests tied to agreed outcomes, not internal steps or the code’s current behavior; skip TDD for trivial edits and throwaway experiments.

## 4. Stop at design conflicts

If implementation exposes a gap or requires changing an agreed decision, constraint, or architecture boundary, stop and discuss it with me before proceeding. If we agree to change the design and it is written down, update that design artifact.

## 5. Finish

Verify the implementation against the agreed outcomes and constraints. Report what changed, what passed, and anything still open.
