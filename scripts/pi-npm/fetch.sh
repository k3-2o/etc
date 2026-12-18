#!/usr/bin/env bash
# npm variant of fetch-agentd: install pi packages from npm, no clone needed.
set -euo pipefail

cd "$(dirname "$0")"

manifest="pkgs.txt"
install_all=0
if [ "${1:-}" = "--all" ]; then
  install_all=1
fi

command -v pi >/dev/null || { echo "✗ pi not found: install it first" >&2; exit 1; }
[ -f "$manifest" ] || { echo "✗ missing $manifest" >&2; exit 1; }

# wired names from pi list: strip npm:/git: prefixes, keep last path segment
WIRED="$(pi list --no-approve 2>/dev/null \
  | sed 's/^ *//' | sed -e 's/^npm://' -e 's/^git://' | sed 's|.*/||' | sort -u)" || {
  echo "✗ pi list failed: cannot read package wiring" >&2
  exit 1
}

is_wired() {
  printf '%s\n' "$WIRED" | grep -qxF "$1"
}

mapfile -t pkgs < "$manifest"

installed=0
wired=0
declined=0
failed=0

for line in "${pkgs[@]}"; do
  case "$line" in ''|\#*) continue ;; esac
  pkg="$line"
  bare="${pkg##*/}"

  if is_wired "$bare"; then
    wired=$((wired + 1))
    continue
  fi

  answer=""
  if [ "$install_all" -eq 0 ]; then
    desc="$(npm view "$pkg" description 2>/dev/null || true)"
    echo
    echo "$pkg: ${desc:-$pkg}"
    read -r -p "install $pkg? [y/N] " answer || answer=""
  fi

  if [ "$install_all" -eq 1 ] || [ "$answer" = "y" ] || [ "$answer" = "Y" ]; then
    if pi install "npm:$pkg"; then
      installed=$((installed + 1))
    else
      echo "✗ pi install failed: $pkg" >&2
      failed=$((failed + 1))
    fi
  else
    declined=$((declined + 1))
  fi
done

echo
echo "installed: $installed  already wired: $wired  declined: $declined"

[ "$failed" -eq 0 ] || exit 1