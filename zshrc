# ============================================================================
#  zshrc — ~/.zshrc (symlinked from Ye-Myint-Oo/neovim dotfiles repo)
#  Zinit-based Zsh setup (replaces Oh My Zsh).
# ============================================================================

# Powerlevel10k instant prompt. Keep near the top of the file.
if [[ -r "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh" ]]; then
  source "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh"
fi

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

# --------------------------------------------------------------- prompt
# Powerlevel10k (config in ~/.p10k.zsh). To use Starship instead, comment the
# two lines below and uncomment: eval "$(starship init zsh)"
zinit ice depth=1
zinit light romkatv/powerlevel10k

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

# ------------------------------------------------------------ prompt config
[[ ! -f ~/.p10k.zsh ]] || source ~/.p10k.zsh

# -------------------------------------------------------------------- nvm
export NVM_DIR="$HOME/.nvm"
[ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"
[ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"
