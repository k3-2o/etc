# ~/.bashrc: bash fallback only. zsh (.zshrc) is the daily shell.
# This file carries the environment bash needs; prompt, aliases, and
# completion cosmetics live in zsh.

case $- in
    *i*) ;;
      *) return;;
esac

# nvm
export NVM_DIR="$HOME/.nvm"
[ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"

# pnpm
export PNPM_HOME="/home/k2/.local/share/pnpm"
case ":$PATH:" in
  *":$PNPM_HOME:"*) ;;
  *) export PATH="$PNPM_HOME:$PATH" ;;
esac

. "$HOME/.local/bin/env"
. "$HOME/.cargo/env"

# starship prompt
eval "$(starship init bash)"

export TESSDATA_PREFIX=~/.local/share/tessdata

# Force IPv4 in Node via undici preload (--dns-result-order is buggy with fetch).
export NODE_OPTIONS="--require=$HOME/.pi/agent/scripts/force-ipv4.cjs"

# GH token from plain file (avoids keyring unlock prompt after reboot).
export GH_TOKEN="$(cat "$HOME/.config/gh/token" 2>/dev/null)"

# yazi: q quits into the browsed dir; Q stays
y() {
	local tmp cwd
	tmp="$(mktemp -t "yazi-cwd.XXXXXX")"
	command yazi "$@" --cwd-file="$tmp"
	IFS= read -r -d '' cwd < "$tmp"
	[ "$cwd" != "$PWD" ] && [ -d "$cwd" ] && builtin cd -- "$cwd" || builtin true
	command rm -f -- "$tmp"
}
yz() { y "$@"; }
yazi() { y "$@"; }

# Generated for envman. Do not edit.
[ -s "$HOME/.config/envman/load.sh" ] && source "$HOME/.config/envman/load.sh"
# pi shell-follow (pi-move): cd to the session dir after pi exits
pi() {
  command pi "$@"
  local f="$HOME/.pi/agent/exit-cwd"
  [ -f "$f" ] && cd "$(cat "$f")"
}
