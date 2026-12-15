---
name: write-docs
description: "Must read before writing or editing README or codebase docs."
---

# Documentation

Keep the README lean: what it is, why care, quickest start, links out. Everything deeper lives in its own doc; the README routes by reader intent, not file name.

Two filters on every sentence:

- **Cut every word or phrase that does no work.** If the sentence survives without it, it goes.
- **Use the short, everyday word.** "Use", not "utilize"; "help", not "facilitate".

## 1. Scope it

- Apply to the README and docs/ only. Not for changelogs or code comments.

## 2. Sort it

- Sweep every place the topic's material lives (docs, chat history, notes) before writing.
- Classify each document by the reader's need. Keep it focused on one type;
  link to other types rather than blurring them:
  - Tutorial: "I want to learn." A guided lesson that builds skill through doing.
  - How-to: "I need to do this." Practical steps for reaching a real goal.
  - Reference: "I need a fact." Accurate, complete, reliable information.
  - Explanation: "I want to understand why." Context and background that connect
    ideas and decisions.

## 3. Shape it

- Place independent pieces as separate docs linked from the README table; pieces that hang together share one doc.
- Arrange by the type's rules (how-to: execution order; reference: exhaustive), never by discovery order.
- Link volatile to stable (tutorial to reference, how-to to explanation), never the reverse.
- Make link text say where it goes, never "click here".

## 4. Write it

Use ASD-STE100 principles: choose plain, precise words; prefer short, active
sentences with one idea each; use terms consistently and explain necessary
jargon.

## 5. Cut it

- Evict any word, phrase, sentence, or paragraph the idea survives without. Sentences get evicted from inside paragraphs.
- Link, don't repeat: if it exists elsewhere, point at it, don't copy it.

## 6. Keep it true

- Update docs in the same change that alters behavior. Outdated docs are bugs, not debt.
- Name the audience: "Python devs new to async", never "developers". State what the reader can do after reading.
- Deprecate in writing: announce one release before removal, with the migration path.

## 7. Review

- Read it as a tired engineer: what is this, who is it for, which mode, where next.
- Fix a sentence that needs a second read now, not later.
