# Prevent PATH growth in nested shells.
typeset -U path PATH
export PATH="$HOME/.cargo/bin:/usr/local/bin:$PATH"

autoload -Uz compinit && compinit
zstyle ':completion:*' menu select
zstyle ':completion:*' matcher-list 'm:{a-z}={A-Z}'

eval "$(starship init zsh)"

alias oc="opencode"
alias ls="eza --icons"
alias cat="bat"
alias sys="btop"
alias ff="fastfetch"
alias zz="zellij"
# Launch Obsidian without terminal output.
alias obsidian='obsidian > /dev/null 2>&1 & disown'
alias update-just='curl -LsSf https://just.systems/install.sh | bash -s -- --to ~/.local/bin'

[ -f /usr/share/doc/fzf/examples/key-bindings.zsh ] && source /usr/share/doc/fzf/examples/key-bindings.zsh

HISTFILE=~/.zsh_history
HISTSIZE=5000
SAVEHIST=5000
# Share Zellij history and discard duplicate or padded entries.
setopt SHARE_HISTORY HIST_IGNORE_DUPS HIST_REDUCE_BLANKS

export NVM_DIR="$HOME/.nvm"
[ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh"
[ -s "$NVM_DIR/bash_completion" ] && . "$NVM_DIR/bash_completion"

# Keep the cursor a blinking beam.
_fix_cursor() {
    printf '\e[5 q'
}
precmd_functions+=(_fix_cursor)

export PATH="$HOME/.config/emacs/bin:$PATH"
export EDITOR="nvim"
export VISUAL="nvim"

export BUN_INSTALL="$HOME/.bun"
[ -s "$HOME/.bun/_bun" ] && source "$HOME/.bun/_bun"
export PATH="$HOME/.local/bin:$BUN_INSTALL/bin:$PATH"

export ANDROID_HOME="$HOME/Android"
export PATH="$PATH:$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$HOME/.local/zig"
export KUBECONFIG="$HOME/.kube/config"

export PATH="$HOME/.local/go/bin:$HOME/go/bin:$PATH"

[ -f "$HOME/.zshrc.local" ] && source "$HOME/.zshrc.local"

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

# GH token avoids the keyring prompt after reboot.
export GH_TOKEN="$(cat "$HOME/.config/gh/token" 2>/dev/null)"

[ -s "$HOME/.config/envman/load.sh" ] && source "$HOME/.config/envman/load.sh"

# pi shell-follow (pi-move): cd to the session dir after pi exits
pi() {
  command pi "$@"
  local f="$HOME/.pi/agent/exit-cwd"
  [ -f "$f" ] && cd "$(cat "$f")"
}
