---
description: "setup automatic code checks"
---


I want to set up auto code checks and better existing ones.

1. I judge always no immediate writes.

2. First lint rules: Read the write-code skill. Go through and identify
   guidelines that are machine-checkable, then propose candidates for custom
   rules based on the language stack's linters (ruff, oxlint or ESLint, clippy,
   golangci-lint, extra).

3. Beyond linters. Consider and suggest other static or dynamic analysis tools
   where appropriate, depending on the project's complexity, requirements,
   and risk profile.

4. Establish a unified quality-check architecture:
   
   - Just: Provide a consistent task interface for development commands
     ("lint", "typecheck", "test", "build", "check", etc.).
   - Pre-commit: Centralize repository checks in ".pre-commit-config.yaml",
     covering formatting, file validation, whitespace, secrets, mirrors and other
     appropriate lightweight checks.
   - CI: Independently enforce the same quality standards, alongside
     project-wide verification.

5. Configure each layer sensibly:
   
   - Just: Expose clear, reusable commands. Aggregate related checks where
     appropriate without hiding individual commands.
   - Pre-commit: Use one configuration, pinned hook revisions, fast
     staged-files-only local execution and appropriate file filters. Avoid
     unnecessarily expensive or duplicated hooks.
   - CI: Run "pre-commit run --all-files" using the same configuration,
     alongside linting, type checking, tests and builds. Ensure required
     checks can gate merges.
   - Keep tool versions and execution environments consistent between local
     development and CI. Avoid unnecessary dependencies and overlapping tools.

1. Test the setup and make sure everything is configured properly.