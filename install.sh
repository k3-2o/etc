#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

# stow is a hard dependency: install it if missing (sudo prompts only if it demands)
if ! command -v stow >/dev/null; then
  echo "stow not found, installing..."
  if [ "$(id -u)" -eq 0 ]; then SUDO=""; else SUDO="sudo"; fi
  case "$(command -v apt-get || command -v dnf || command -v pacman || command -v zypper || command -v apk)" in
    */apt-get) $SUDO apt-get update -qq && $SUDO apt-get install -y stow ;;
    */dnf)     $SUDO dnf install -y stow ;;
    */pacman)  $SUDO pacman -S --noconfirm stow ;;
    */zypper)  $SUDO zypper --non-interactive install stow ;;
    */apk)     $SUDO apk add stow ;;
    *) echo "no supported package manager; install stow manually" >&2; exit 1 ;;
  esac
  command -v stow >/dev/null || { echo "stow install failed" >&2; exit 1; }
fi

if [ -d .git ]; then
  ln -sfn ../../scripts/pre-commit .git/hooks/pre-commit
  echo "hook installed: scripts/pre-commit"
fi

# app-writable dirs stay real; stow must never fold them
for d in .config .pi/agent .config/opencode; do
  mkdir -p "$HOME/$d"
done

backup_dir="$HOME/etc-backup-$(date +%Y%m%d-%H%M%S)"
backed_up=0

for pkg in */; do
  pkg="${pkg%/}"
  case "$pkg" in scripts|docs) continue ;; esac
  [ -n "$(find "$pkg" -type f -print -quit)" ] || {
    echo "skip (empty): $pkg"
    continue
  }

  while IFS= read -r file; do
    rel="${file#"$pkg"/}"
    target="$HOME/$rel"
    if [ -e "$target" ] && [ "$(readlink -f "$target")" != "$(readlink -f "$file")" ]; then
      mkdir -p "$backup_dir/$(dirname "$rel")"
      mv "$target" "$backup_dir/$rel"
      echo "backed up: $rel"
      backed_up=$((backed_up + 1))
    fi
  done < <(find "$pkg" -type f)

  stow -t "$HOME" "$pkg"
  echo "stowed: $pkg"
done

# land in zsh so the stowed config loads (guarded; effective next login)
if command -v zsh >/dev/null && [[ "${SHELL:-}" != */zsh ]]; then
  zsh_path="$(command -v zsh)"
  if [ "$(id -u)" -eq 0 ]; then SUDO=""; else SUDO="sudo"; fi
  if $SUDO chsh -s "$zsh_path" "$(id -un)"; then
    echo "default shell -> $zsh_path (effective next login)"
  else
    echo "warn: could not set default shell to $zsh_path" >&2
  fi
fi

if [ "$backed_up" -gt 0 ]; then
  echo "done. $backed_up file(s) backed up to $backup_dir"
else
  echo "done. nothing needed backing up"
fi
