# ============================================================================
#  zshrc — ~/.zshrc (symlinked from Ye-Myint-Oo/neovim dotfiles repo)
#  Zinit-based Zsh setup (replaces Oh My Zsh).
# ============================================================================

# --------------------------------------------------------------- environment
# Homebrew (macOS / Linuxbrew)
if [[ -x /opt/homebrew/bin/brew ]]; then
  eval "$(/opt/homebrew/bin/brew shellenv)"
elif [[ -x /home/linuxbrew/.linuxbrew/bin/brew ]]; then
  eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv)"
fi

export PATH="$HOME/.local/bin:$PATH"
export PATH="/Users/yemyintoo/env/flutter/bin:$PATH"
export PATH="$HOME/.antigravity/antigravity/bin:$PATH"

# --------------------------------------------------------- Zinit bootstrap
ZINIT_HOME="${XDG_DATA_HOME:-${HOME}/.local/share}/zinit/zinit.git"
if [ ! -d "$ZINIT_HOME" ]; then
  mkdir -p "$(dirname "$ZINIT_HOME")"
  git clone https://github.com/zdharma-continuum/zinit.git "$ZINIT_HOME"
fi
source "${ZINIT_HOME}/zinit.zsh"

# --------------------------------------------------------- core plugins
zinit light zsh-users/zsh-completions
zinit light zsh-users/zsh-autosuggestions

# Completions (fzf-tab must be loaded after compinit)
fpath+=~/.zfunc
autoload -Uz compinit && compinit -i
zinit light Aloxaf/fzf-tab

# Syntax highlighting must be loaded last
zinit light zsh-users/zsh-syntax-highlighting

# --------------------------------------------------------- CLI integrations
if command -v fzf >/dev/null 2>&1; then
  source <(fzf --zsh)
fi

if command -v zoxide >/dev/null 2>&1; then
  eval "$(zoxide init zsh)"
fi

# ------------------------------------------------------------------ prompt
# Starship (config in ~/.config/starship.toml, installed by install.sh)
if command -v starship >/dev/null 2>&1; then
  eval "$(starship init zsh)"
fi

# -------------------------------------------------------------------- nvm
export NVM_DIR="$HOME/.nvm"
[ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"
[ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"
