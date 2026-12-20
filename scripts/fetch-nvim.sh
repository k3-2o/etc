#!/usr/bin/env bash
set -euo pipefail

nvim_dir="$HOME/.config/nvim"
repo_url="https://github.com/nvim-lua/kickstart.nvim"

if [ -d "$nvim_dir" ]; then
  echo "nvim config already present: $nvim_dir"
  exit 0
fi

mkdir -p "$(dirname "$nvim_dir")"
git clone "$repo_url" "$nvim_dir"
echo "kickstart.nvim cloned into $nvim_dir"
echo "first nvim launch bootstraps its plugins; edit init.lua to taste"
