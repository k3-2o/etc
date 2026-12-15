---
name: tdd
description: "Test-driven development. Must read before fixing bugs, or when the user wants red-green-refactor."
---

# Test-Driven Development

Change behavior the canonical way (Beck): a test list, one failing test at a time, enough code to pass it, refactor, repeat until the list is empty.

## 1. Scope

- Apply to any behavior change: feature, bug fix, regression, risky refactor.
- Skip trivial edits (comments, renames) and throwaway experiments; say so and implement directly.
- Stop and say so when no failing test can express the symptom. Do not guess a fix the loop cannot verify.

## 2. List the tests

- Write the list first: happy path, edge cases, and behavior that must keep working. Keep implementation design off it.
- Keep the list somewhere it survives (a scratch file, or prefer to ask first), show it, and tick items as they pass.
- Let discovered cases join the list.

## 3. Go red

- Do not slice horizontally by writing all tests before any code. It makes the list look done before a single behavior has been observed. Work one vertical slice at a time: red, green, refactor, next item.
- Turn one item into a unit test in Arrange-Act-Assert form. Prefer the one that settles an interface decision, at a public seam confirmed with the user.
- Test only at that seam: no private methods, internal collaborators, or side channels. Use test doubles only for time, randomness, and remote systems.
- Watch it fail for the missing behavior, not a broken setup.

## 4. Go green

- Write no more production code than the test demands. No speculative features.
- Pass for real: never weaken assertions or paste computed values into the expected.
- Read and follow the **write-code** skill while writing.

## 5. Refactor

- Refactor only while green, and no further than this change needs. Duplication alone does not justify a merge.
- Improve production code before the test. Keep tests pinned to behavior, not structure: a test that breaks on a refactor is implementation-coupled.

## 6. Fix bugs the same way

- Let the bug report write the list; the first test reproduces the reported symptom.
- Write the regression test at the real seam before the fix. Watch it fail, fix, watch it pass; the test stays as the guard.
- Build the feedback loop first for a hard bug (reproduce, then hypothesize). Say plainly when no seam reaches the bug.

## 7. Prove and finish

- Keep tests deterministic: freeze the clock, seed randomness, reset state, poll instead of sleeping.
- Quarantine and fix a flaky test, never ignore it.
- Cut dead assertions.
- Verify a doubted fixture against the live system.
- Stop when the list is empty: every entry failed for the right reason, everything green, no code beyond what the tests demanded.

## Example

A cart service applies a 10% discount above $100. One feature, walked through:

1. **Scope**: a behavior change.
2. **List**: no discount below threshold; at threshold; above; rounded to cents; existing items unchanged.
3. **Red**: one test at the cart's public seam fails: no discount exists yet.
4. **Green**: the minimum discount calculation passes.
5. **Refactor**: threshold and rate get names; tests stay behavioral.
6. **Prove**: rounding pinned, no sleeps, no dead assertions, list empty.
