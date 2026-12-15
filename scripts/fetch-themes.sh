#!/usr/bin/env bash
set -euo pipefail

themes_dir="$HOME/.config/alacritty/themes"
repo_url="https://github.com/alacritty/alacritty-theme"

if [ -d "$themes_dir/.git" ]; then
  echo "themes already present: $themes_dir"
  exit 0
fi

mkdir -p "$(dirname "$themes_dir")"
git clone --depth 1 "$repo_url" "$themes_dir"
echo "themes fetched into $themes_dir"
echo "alacritty.toml imports themes/themes/rose_pine.toml — adjust the import to taste"
