---
description: "Write an I-PASS session-resumption handoff"
---

Write `.agents/handoff/YYYY-MM-DD-HHMM.md` (create the dir if missing).
Header (written once, never edited): author, branch, commit, uncommitted
files. In a git repo, add `.agents/` to `.gitignore` when missing.

## Body template

Use I-PASS. Keep each section's brief.

```markdown
## Impact / severity
<how far along the work is, what state it is in, what is blocked>

## Project state
<what this session did, with file paths: research read, specs changed, decisions taken, code touched>

## Action list
<numbered next steps in concrete order, each with its file, line range, or command>

## Situation awareness / contingencies
<what can go wrong next session and what to do: failing tests, flaky setup, decisions waiting on me, deferred items with their reason>

## Synthesis / read-back
<artifacts the next session must open before acting>
```

## Rules

- Link, do not retell: cite file paths, commit history, docs; never restate what already lives in specs, plans, commits.
- Make claims verifiable: cite the relevant path, line, symbol, hash, or command.
- Name ownership: for each area touched, say who last shaped it.
- Verify what is written: a missing or contradicting statement; stop and reconcile.
- The handoff must instruct the next session to: read back, restate state and actions, and wait for my go before acting.

Return only the handoff file path.
