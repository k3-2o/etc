#!/usr/bin/env bash
set -euo pipefail

# handshake: which editor and terminal the OS uses. Re-runnable.
# covers slots the repo can't own as stowed config.

set_editor() {
  local path
  path="$(command -v nvim || command -v vim || true)"
  [ -n "$path" ] || { echo "✗ no editor found"; exit 1; }
  sudo update-alternatives --install /usr/bin/editor editor "$path" 100
  sudo update-alternatives --set editor "$path"
  echo "editor -> $path"
}

set_terminal() {
  command -v alacritty >/dev/null || { echo "✗ alacritty not found"; exit 1; }
  if gsettings get org.cinnamon.desktop.default-applications.terminal \
      exec >/dev/null 2>&1; then
    gsettings set org.cinnamon.desktop.default-applications.terminal exec alacritty
    gsettings set org.cinnamon.desktop.default-applications.terminal exec-arg --
    echo "terminal -> alacritty (cinnamon slot)"
  fi
  [ -L /etc/alternatives/x-terminal-emulator ] \
    && echo "x-terminal-emulator -> $(readlink /etc/alternatives/x-terminal-emulator)"
}

set_editor
set_terminal