#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

problems=0

for pkg in */; do
  pkg="${pkg%/}"
  [ "$pkg" = "scripts" ] && continue
  [ -n "$(find "$pkg" -type f -print -quit)" ] || continue

  while IFS= read -r file; do
    rel="${file#"$pkg"/}"
    target="$HOME/$rel"
    if [ ! -e "$target" ] && [ ! -L "$target" ]; then
      echo "BROKEN: $rel (target missing)"
      problems=$((problems + 1))
    elif [ ! -L "$target" ]; then
      echo "REVIVED: $rel (real file replaced the symlink)"
      problems=$((problems + 1))
    elif [ "$(readlink -f "$target")" != "$(readlink -f "$file")" ]; then
      echo "HIJACKED: $rel -> $(readlink "$target")"
      problems=$((problems + 1))
    fi
  done < <(find "$pkg" -type f)
done

if [ "$problems" -gt 0 ]; then
  echo "$problems problem(s) found"
  exit 1
fi

echo "all symlinks intact"
