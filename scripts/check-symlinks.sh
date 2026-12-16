#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

problems=0

for pkg in */; do
  pkg="${pkg%/}"
  case "$pkg" in scripts|docs) continue ;; esac
  [ -n "$(find "$pkg" -type f -print -quit)" ] || continue

  while IFS= read -r file; do
    rel="${file#"$pkg"/}"
    target="$HOME/$rel"
    src="$(readlink -f "$file")"
    dst="$(readlink -f "$target" 2>/dev/null || true)"

    if [ -z "$dst" ]; then
      echo "BROKEN: $rel (target missing)"
      problems=$((problems + 1))
    elif [ "$dst" != "$src" ] && [ -L "$target" ]; then
      echo "HIJACKED: $rel -> $(readlink "$target")"
      problems=$((problems + 1))
    elif [ "$dst" != "$src" ]; then
      echo "REVIVED: $rel (real file replaced the symlink)"
      problems=$((problems + 1))
    fi
  done < <(find "$pkg" -type f)
done

if [ "$problems" -gt 0 ]; then
  echo "$problems problem(s) found"
  exit 1
fi

echo "all symlinks intact"