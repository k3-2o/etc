# Design

How this repo actually works, and why.

## The model

One source of truth: the repo at `~/etc`. Your home folder holds pointers
(symlinks) to files and folders inside it. Edit a file from home and you edit
the repo. Add a file to the repo and it shows up in home.

Two tools do two jobs:

- **git** versions the config. History, rollback, clone to a new machine.
- **stow** makes the pointers from `$HOME` into the repo.

## The fold rule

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

- `install-clis.sh` — installs the tools in `clis.txt` (sys/gh/app/font/webi).
- `update-clis.sh` — check, update, and pin tool versions.
- `set-defaults.sh` — machine handshake: editor and terminal slots.
- `check-symlinks.sh` — verifies every repo file is linked in `$HOME`.
- `pre-commit` — installed by install.sh; scans staged files for secrets,
  validates shell/TOML/JSON syntax.
- `fetch-themes.sh` — clones alacritty themes (53 MB, regenerable, out of git).
- `fetch-agentd.sh` — clones `agent.d` into `~/.workspaces/projects/agent.d`,
  runs `bun install`, then wires packages into pi via `pi install` (local
  paths). Already-wired packages are skipped silently; unwired ones prompt
  y/N with a description. `--all` wires everything without prompting.
  "Already wired" comes from `pi list`, pi's own reader of the wiring,
  not from hand-editing settings.json.
  The clone is the working copy: edit in place, pi picks changes up on
  restart. Order matters: pi and bun must exist first (install-clis.sh).

## Inventory

| package | what it is |
|---|---|
| zsh, bash, git, tmux, zellij | shells and multiplexer |
| alacritty, starship, yazi | terminal + prompt + file manager |
| gh | github cli config (no token) |
| pi | this harness's prompts, skills, extensions |
| opencode | its config, commands, skills, plugins |

Deferred: `nvim/` (complex: plugin state can live inside the config dir).
Dropped by usage evidence: helix, doom, fish, ranger, xfce4, btop.

## Known drift

The `recall` skill has two copies (pi and opencode) that differ. Both
versions are kept on purpose; reconcile only when one becomes the clear
winner.

## TODO

- Nerd font entry list: add the families actually used once they're chosen.
- ueberzugpp: possible upstream issue asking for release binaries, so eget
  can fetch it instead of OBS/compile.
- More handshake functions in `scripts/set-defaults.sh` get added later on
  when needed (browser slot is the likely first).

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

- No secrets, ever. The repo must not need any.
- Irreplaceable files go in the repo; regenerable ones get a fetch script
  (`fetch-themes.sh` for alacritty's 53 MB theme pack).
- Machine-local overrides (`.zshrc.local`) stay untracked.