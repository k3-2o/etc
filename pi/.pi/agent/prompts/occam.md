---
description: "Do not multiply entities beyond necessity"
---
Apply Occam's razor: keep the smallest structure that does the job.
Nothing gets cut, or even proposed, without proof it doesn't earn its
existence. A part you can't prove unnecessary is necessary.

## Investigate

Orient through git (`git log --oneline -100`, `git log --stat` for
churn-weight, imports for coupling), then read each suspect part until
you can state, with evidence, what it does, who calls it, and what
breaks if it goes. Gather for every candidate:

- Callers: who uses it, how often, with what. One caller is not proof
  of uselessness.
- History: `git log` the part. Recent, deliberate additions stay unless
  their reason is gone.
- Purpose: one sentence on what problem it solves. Cannot state it?
  Candidate. Already solved elsewhere? Cut this one, keep the other.
- Deletion test: trace what reappears in callers if it goes. Name it.

Do not cut while investigating.

## Present only proven findings

Present only candidates you are ~90% sure are unnecessary — evidence
attached to each. No hunches, no "worth investigating". Close the list
by explaining why these are the only ones the codebase yields; if none
hold weight, say so and explain why the project's nature leaves nothing
removable. Then stop. Remove nothing until I pick.
