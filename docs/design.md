# Design

## Model

`~/etc` is the source of truth. GNU Stow links files from the repo into `$HOME`; editing a link edits the repo. Git provides history and rollback.

Stow can link a whole directory as one unit (folding) or keep the home directory real and link files inside it. `install.sh` keeps these app-writable directories real:

- `.config`
- `.pi/agent`
- `.config/opencode`

Apps write data into these directories, so Stow must not fold them. The list is explicit because a fresh home directory cannot show what apps will write there later.

## `install.sh`

A directory in the repo maps to a directory in `$HOME`. Depending on what
else lives in that home directory, stow either:

- **folds** it — one link to the whole repo folder, so files you add to the
  repo appear in home automatically, or
- **keeps it real** — a real folder in home that holds a few file links.

Foldable: folders you own completely — prompts, skills, `~/.config/yazi`.
Never folded: folders where apps write their own junk — `.config` (every
program on earth), `.pi/agent` (sessions, auth), `.config/opencode`
(node_modules, service.json). `install.sh` holds that list:

```bash
for d in .config .pi/agent .config/opencode; do mkdir -p "$HOME/$d"; done
```

It is hardcoded on purpose. Whether a directory collects unmanaged junk is
one bit of real-world knowledge the repo cannot derive: on a fresh machine
those directories don't exist yet, so no logic can see what will land in
them. Every dotfiles tool that solves this stores that fact somewhere
(chezmoi uses `.chezmoi*` files in the repo). We store it as three lines in
one script. The alternatives were worse:

- `stow --no-folding` — never folds, so adding a prompt or skill means
  re-running install. Dumb for folders you grow over time.
- a meta file with the list — same information, more indirection.
- "self-healing" unfold detection — reacts to junk after it appears;
  clever, and a worse deal than three hardcoded lines.

## install.sh

Runs on every new machine. In order:

1. Installs the pre-commit hook.
2. Creates the app-writable dirs (the guard list above) so stow descends
   into them instead of folding them.
3. For each package: moves any unmanaged real file it would clobber into
   `~/etc-backup-<timestamp>/`, then stows it. Idempotent — safe to re-run.

The backup check compares real paths: a target is only backed up when
`readlink -f target != readlink -f repo file`. It must never treat a file
reached through a folded link as unmanaged — a previous version did, and
"the safety net" moved a package's own files out of the repo. See git
history under `fix(install): never back up files reached through folds`.

## scripts/check-symlinks.sh

Watchdog. Verifies every repo file resolves to the right place in `$HOME`,
using `readlink -f` so folded links count as intact. Reports:

- `BROKEN` — target missing
- `REVIVED` — a real file replaced the link
- `HIJACKED` — link points somewhere other than the repo

Run it when something acts weird. Exits 1 on any drift.

## scripts/pre-commit

Git hook, installed by install.sh, runs on every commit. Scans staged files
for secret patterns (`auth.json`, private keys, tokens, api keys) and
validates shell/TOML/JSON syntax. Literal values are flagged; `$VAR` and
`$(cmd)` references are not.

## Scripts

| Script | Purpose |
|---|---|
| `scripts/install-clis.sh` | Install tools listed in `clis.txt`. |
| `scripts/update-clis.sh` | Check or update installed tool versions. |
| `scripts/set-defaults.sh` | Set the system editor and terminal. |
| `scripts/pre-commit` | Check staged files for secrets and syntax errors. |
| `scripts/fetch-themes.sh` | Clone Alacritty themes into `~/.config/alacritty/themes` (53 MB, outside Git). |
| `scripts/fetch-agentd.sh` | Clone `agent.d` to `~/.workspaces/projects/agent.d`, install dependencies, and offer unwired packages to `pi install`. `--all` skips prompts. |

The `agent.d` clone is the working copy; Pi loads local package paths after restart.

`clis.sh check` verifies tools from `clis.txt` and reports symlink drift: `BROKEN` (missing target), `REVIVED` (link replaced by a real file), or `HIJACKED` (link points elsewhere). It exits nonzero if it finds drift.

`clis.sh check` verifies tools from `clis.txt` and reports symlink drift: `BROKEN` (missing target), `REVIVED` (link replaced by a real file), or `HIJACKED` (link points elsewhere). It exits nonzero if it finds drift.

The pre-commit hook scans staged files for secret patterns and checks shell, TOML, and JSON syntax. It allows environment-variable and command substitutions.

## CLI installation

Each `clis.txt` line is `tag:spec` plus optional `key=value` fields (`bin=`, `filter=`, `repo=`, `asset=`):

- `sys:` uses the distro package manager.
- `gh:` downloads a GitHub release binary with `eget`; `filter=` is passed to `eget -a` (comma-separated, `^` = anti-match) so multi-asset releases never prompt.
- `manual:` downloads a release asset (`repo=` + `asset=`), extracts the whole tree to `~/.local/<spec>`, and symlinks `bin=` into `~/.local/bin` — for tools whose binary needs sibling files.
- `app:` installs a release `.deb` when upstream publishes one, such as `neovim/neovim-releases`; it falls back to an AppImage when there is no `.deb`.
- `font:` downloads a Nerd Font.
- `webi:` uses webi for non-GitHub sources such as node.

`bin=` names the binary to check on PATH; it defaults to the last path segment of the spec. `clis.sh` skips tools already installed. It tries `webi` as a fallback for `sys:` and `gh:` entries, but not apps, fonts, or manual entries. With no flags it installs and checks; `-i`/`--install` and `-c`/`--check` run one side only.

`update-clis.sh` checks installed versions against release tags. Use `--update TOOL`, `--update-all`, or `--tag TOOL VERSION` to update or pin a tool. Version parsing is best-effort; unrecognized formats report `unknown`.

## Tool installation

`scripts/install-clis.sh` installs the tools named in `clis.txt`. Each line
picks its install source: `sys:` goes to the distro's own manager (apt, dnf,
pacman, zypper, apk), `gh:user/repo` goes to eget (latest GitHub release
binary), `app:` installs an application (.deb via apt, or AppImage into
`~/.local/bin`), `font:` extracts a nerd font into `~/.local/share/fonts`,
and a bare name is a webi lookup. Per tool: skip if already
installed, try the primary source, fall back to webi (never for app/font),
else print MANUAL and keep going. The script bootstraps eget itself when
missing.

`scripts/update-clis.sh` is the sibling: `--check` compares each tool's
installed version against its latest release tag, `--update TOOL` and
`--update-all` upgrade via eget/apt/webi, `--tag TOOL VERSION` pins an exact
release. Version parsing is best-effort; unparseable formats report
unknown instead of guessing.

The split mirrors the fold rule: system-adjacent tools stay with the distro;
fast-moving ones live at the latest official release. The one thing it does
not do is pin versions or update — re-run to install, upgrade via eget,
webi, or the distro manager directly.

## Machine

Linux Mint 22.2, zsh, 2026-12-15. Scope chosen by shell-history usage, not
app lists.

## Rules

- Keep secrets out of the repo.
- Track irreplaceable files. Fetch regenerable files with scripts.
- Keep machine-local overrides such as `.zshrc.local` untracked.
