#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

command -v stow >/dev/null || {
  echo "stow not found. Install it: sudo apt install stow" >&2
  exit 1
}

ln -sfn ../../scripts/pre-commit .git/hooks/pre-commit
echo "hook installed: scripts/pre-commit"

# shared dirs stay real; stow must never fold them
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

if [ "$backed_up" -gt 0 ]; then
  echo "done. $backed_up file(s) backed up to $backup_dir"
else
  echo "done. nothing needed backing up"
fi
