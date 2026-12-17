#!/usr/bin/env bash
set -euo pipefail

REPO_URL="git@github.com:k3-2o/agent.d.git"
REPO_DIR="$HOME/.workspaces/projects/agent.d"
PI_AGENT_DIR="$HOME/.pi/agent"

install_all=0
if [ "${1:-}" = "--all" ]; then
  install_all=1
fi

command -v pi >/dev/null || { echo "✗ pi not found: install it first (see clis.txt)" >&2; exit 1; }

if [ -d "$REPO_DIR/.git" ]; then
  echo "repo present: $REPO_DIR"
else
  mkdir -p "$(dirname "$REPO_DIR")"
  git clone "$REPO_URL" "$REPO_DIR"
  echo "cloned: $REPO_DIR"
fi

command -v bun >/dev/null || { echo "✗ bun not found: install it first (see clis.txt)" >&2; exit 1; }
( cd "$REPO_DIR" && bun install )

WIRED_PATHS="$(pi list --no-approve 2>/dev/null | sed 's/^ *//')" || {
  echo "✗ pi list failed: cannot read package wiring" >&2
  exit 1
}

is_installed() {
  printf '%s\n' "$WIRED_PATHS" | grep -qxF "$1"
}

shopt -s nullglob
installed=0
wired=0
declined=0
failed=0

for pkg_dir in "$REPO_DIR"/packages/*/; do
  name="$(basename "$pkg_dir")"
  target="$(cd "$pkg_dir" && pwd)"
  rel="$(realpath --relative-to="$PI_AGENT_DIR" "$target")"

  if is_installed "$target"; then
    wired=$((wired + 1))
    continue
  fi

  answer=""
  if [ "$install_all" -eq 0 ]; then
    desc="$(jq -r '.description // ""' "$pkg_dir/package.json")"
    echo
    echo "$name: $desc"
    read -r -p "install $name? [y/N] " answer || answer=""
  fi

  if [ "$install_all" -eq 1 ] || [ "$answer" = "y" ] || [ "$answer" = "Y" ]; then
    if ( cd "$PI_AGENT_DIR" && pi install "$rel" ); then
      installed=$((installed + 1))
    else
      echo "✗ pi install failed: $name" >&2
      failed=$((failed + 1))
    fi
  else
    declined=$((declined + 1))
  fi
done

echo
echo "installed: $installed  already wired: $wired  declined: $declined"

[ "$failed" -eq 0 ] || exit 1