---
name: changelog
description: "Use when updating CHANGELOG.md."
---

The changelog is read by people who are not you. An entry earns its place only
when a user or contributor outside the author learns something from it.
Default is exclusion: when in doubt, leave it out.

## Read the commits

- Base: the most recent tag, `git describe --tags --abbrev=0`, unless a version is given.
- Gather changes since: `git log <base>..HEAD`.
- Read the existing changelog (`CHANGELOG.md`, or `CHANGELOG` if missing) for unrecorded changes and style.

## Reader test

Run it per change: does a reader who only consumes the project care? Redundant, always:

- comment edits or removals
- internal refactors with no user-visible effect
- CI, tooling, and dependency churn that changes nothing a user sees
- housekeeping and personal touch-ups
- typo fixes and doc polish with no user-visible effect

Unclear effect means no entry.

## Write

- Work only in "Unreleased"; create it in the file's existing style if absent. Append, never replace.
- One entry per user-visible fact. Follow Keep a Changelog: `Added`, `Changed`, `Deprecated`, `Removed`, `Fixed`, `Security`; breaking changes first, marked `**Breaking:**`.
- One line per entry: enough context to understand the change, no narrative. Put detail in the PR or commit.
- Past-tense verb to start; backtick code references; PR numbers, never commit hashes.
- Preserve headings, bullet style, ordering, spacing.

## Release

- On release, `## [Unreleased]` becomes `## [<version>] - <YYYY-MM-DD>`.
