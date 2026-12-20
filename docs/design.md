# Design

## Model

`~/etc` is the source of truth. Stow links files into `$HOME`; editing a link edits the repo.

Stow folds a directory into one link. `install.sh` pre-creates these app-writable dirs so stow links *inside* them instead. Apps write their own files there, and a fresh home can't show which dirs those are:

- `.config`
- `.pi/agent`
- `.config/opencode`

## Scripts

| Script | Purpose |
|---|---|
| `install.sh` | Ensure stow, install hook, back up, stow packages. |
| `scripts/clis.sh` | Install tools listed in `clis.txt` (format documented in its header); `check` verifies tools and symlinks. |
| `scripts/update-clis.sh` | Check or update installed tool versions. |
| `scripts/set-defaults.sh` | Set the system editor and terminal. |
| `scripts/pre-commit` | Check staged files for secrets and syntax errors. |
| `scripts/fetch-*.sh` | Clone out-of-git assets into place: alacritty themes, `agent.d`, nvim's kickstart config. |

The `agent.d` clone is the working copy; Pi loads local package paths after restart.

`clis.sh check` verifies tools from `clis.txt` and reports symlink drift: `BROKEN` (missing target), `REVIVED` (link replaced by a real file), or `HIJACKED` (link points elsewhere). It exits nonzero if it finds drift.

The pre-commit hook's secret scan allows environment-variable and command substitutions.

## Rules

- Keep secrets out of the repo.
- Track irreplaceable files. Fetch regenerable files with scripts.
- Keep machine-local overrides such as `.zshrc.local` untracked.
