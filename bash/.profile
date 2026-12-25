# ~/.profile: login shells only. zsh does not read this file.

if [ -n "$BASH_VERSION" ] && [ -f "$HOME/.bashrc" ]; then
    . "$HOME/.bashrc"
fi

# set PATH so it includes user's private bin if it exists
if [ -d "$HOME/bin" ] ; then
    PATH="$HOME/bin:$PATH"
fi

[ -s "$HOME/.local/bin/env" ] && . "$HOME/.local/bin/env"
[ -s "$HOME/.cargo/env" ] && . "$HOME/.cargo/env"

# Neovim as default editor
export EDITOR=nvim
export VISUAL=nvim

# Generated for envman. Do not edit.
[ -s "$HOME/.config/envman/load.sh" ] && source "$HOME/.config/envman/load.sh"