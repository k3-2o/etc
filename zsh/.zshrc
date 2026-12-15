# 1. THE PATH (Where your tools live)
export PATH="$HOME/.cargo/bin:/usr/local/bin:$PATH"

# 2. THE SHELL ENGINE (Make Tab menus actually look clean)
autoload -Uz compinit && compinit
zstyle ':completion:*' menu select   # This is the "Carapace Fix"
zstyle ':completion:*' matcher-list 'm:{a-z}={A-Z}' # Case-insensitive Tab

# 3. STARSHIP (The prompt you love)
eval "$(starship init zsh)"

# 4. ALIASES (The shortcuts)
alias oc="opencode"
alias ls="eza --icons"
alias cat="bat"
alias lg="lazygit"
alias sys="btop"
alias ff="fastfetch"
alias zz="zellij"
# Fix for Mint's fd-find name

# alias fd='fdfind'

# Annoying one had to shoot the longass output to the voidalias
alias obsidian='obsidian > /dev/null 2>&1 & disown'
alias update-just='curl -LsSf https://just.systems/install.sh | bash -s -- --to ~/.local/bin'

# 5. FZF INTEGRATION (The magic search)
# This pulls the fzf logic into Zsh
[ -f /usr/share/doc/fzf/examples/key-bindings.zsh ] && source /usr/share/doc/fzf/examples/key-bindings.zsh

# 6. CARAPACE (The smart completions)
export CARAPACE_BRIDGES="zsh,fish,bash,inshellisense"
source <(carapace _carapace zsh)

# --- HISTORY SETTINGS ---
# Where the history is saved
HISTFILE=~/.zsh_history
# How many commands to keep in RAM
HISTSIZE=5000
# How many commands to keep on the disk
SAVEHIST=5000

# SHARE the history across all open Zellij panes instantly
setopt SHARE_HISTORY
# Don't save the same command twice in a row
setopt HIST_IGNORE_DUPS
# Remove extra spaces from commands
setopt HIST_REDUCE_BLANKS

export NVM_DIR="$HOME/.nvm"
[ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"  # This loads nvm
[ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"  # This loads nvm bash_completion


# Force cursor to a blinking beam (5) or steady beam (6) on every new prompt
_fix_cursor() {
   echo -ne "\e[5 q"
}

# Run this before every prompt is displayed
precmd_functions+=(_fix_cursor)

# Use beam on startup
echo -ne "\e[5 q"

export PATH="$HOME/.config/emacs/bin:$PATH"

# Use nvim as your default EDITOR
export EDITOR="nvim"
export VISUAL="nvim"


# bun completions
[ -s "/home/k2/.bun/_bun" ] && source "/home/k2/.bun/_bun"

# bun
export BUN_INSTALL="$HOME/.bun"
export PATH="$HOME/.local/bin:$BUN_INSTALL/bin:$PATH"

# flutter SDK
export PATH="$PATH:$HOME/flutter/bin"

# Android SDK
export ANDROID_HOME="$HOME/Android"
export PATH="$PATH:$ANDROID_HOME/cmdline-tools/latest/bin"
export PATH="$PATH:$ANDROID_HOME/platform-tools"
export PATH="$PATH:$HOME/.local/zig"
# opencode
export PATH=/home/k2/.opencode/bin:$PATH
export KUBECONFIG=~/.kube/config

# Docker reminder — disabled 2026-07-01 (idle RAM: ~139 MB)
# Re-enable with: sudo systemctl start docker
# Keep off at boot: already disabled via systemctl
docker() {
  echo "⚠️  Docker was disabled on 2026-07-01 — was idling at 139 MB with zero containers."
  echo "   Run 'sudo systemctl start docker' if you need it, or 'systemctl enable --now docker' to re-enable permanently."
  command docker "$@"
}


export PATH="$HOME/.local/go/bin:$PATH"
export PATH="$HOME/go/bin:$PATH"

[ -f "$HOME/.zshrc.local" ] && source "$HOME/.zshrc.local"
