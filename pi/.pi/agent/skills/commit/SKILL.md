---
name: commit
description: "Use when making a git commit."
---

A commit records value for a reader who is not you. Noise never gets
its own commit or a message line.

## Noise

Always noise:

- comment edits and removals,
- cosmetic touch-ups,
- housekeeping and CI churn,
- artifacts, logs, generated output,
- no-op or half-finished work.

## Steps

1. Gate the change set, then stage only the value, by explicit path.
   Whole-repo staging MUST NOT happen.
2. Commit the value; the message names what a reader gains, never
   the churn.
3. Stage the noise and amend it into the last valid commit with
   `--amend --no-edit`; the message stays the value message.
4. No value at all? Fold the noise straight into the last valid
   commit and skip the value commit.
5. Ask when a file's worth is genuinely ambiguous, or when the last
   commit is already pushed; a pushed commit MUST NOT be rewritten.

## Message

`<type>(<scope>): <summary>`

- type: feat, fix, docs, refactor, chore, test, perf
- scope: short noun for the affected area, optional
- summary: imperative, <= 72 chars, no trailing period

Body only when the subject cannot carry a fact the reader needs.
Commit only, never push.