---
name: recall
description: "Use when referencing a prior session or decision out of context."
compatibility: "Bun"
---

Script: `scripts/recall.mjs`, relative to this skill. Run with
`bun scripts/recall.mjs`.

## Scope

Search past Pi sessions only when context is missing from the current chat.

## Protocol

1. **Choose terms.** Pick two distinctive terms from the reference: names,
   identifiers, unusual phrases, or paths. Avoid generic words and vague
   searches like “anything about X.”

2. **Find a session.**
   `bun scripts/recall.mjs find TERM TERM -n 3 --table`
   Prefer the smallest numeric `span` (`0` means both terms occur in one
   turn), then `title`, `path`, or `partial`. These mean a match only in the
   session title, project path, or a partial term match. Results are already
   ordered; ignore recency.

3. **Read the matching turn.**
   `bun scripts/recall.mjs peek ID LINE`
   Use `-C 1` only if nearby turns are needed. Check `turns` before requesting
   a large range. One find and 1–2 peeks should usually suffice.

4. **Widen only if needed.** Try more sessions (`-n 10`), more context
   (`-C 2`), longer turns (`--width 0`), and better terms. Finally, retry
   with `--self` to include the current session. If nothing matches, say so.

5. **Answer directly.** Include session and line references when useful.
   Quote user turns as shown by `peek`; use `--width 0` for exact wording.
   Never paste raw output or JSON. Tool calls, results, and thinking aren't
   indexed; inspect raw JSONL with `jq` only when the user needs those details.

## Flags

- `find`: `-n` sessions; `-k` hit lines per session; `--width` snippet length
  (`0` = whole turn); `--table` readable output; `--rebuild` refreshes the
  index; `--self` includes the current session.
- `peek`: `ID` is the short handle from `find`; `-C` adds nearby turns;
  `--width` sets turn length (`0` = whole turn).
- For help: `bun scripts/recall.mjs --help`,
  `bun scripts/recall.mjs find --help`, or
  `bun scripts/recall.mjs peek --help`.

The first run builds an index and may take a few seconds; later runs use it.
