#!/usr/bin/env bash
#
# install.sh — one-shot bootstrap for a LazyVim-based Neovim setup.
#
#   ./install.sh                                              # local file (recommended)
#   curl -fsSL https://raw.githubusercontent.com/Ye-Myint-Oo/neovim/main/install.sh | bash
#
# Supports: macOS (Intel/Apple Silicon), Linux, WSL2.
# Refuses: Windows (native), WSL1, HOME on a Windows drive.
#
# Env overrides:
#   INSTALL_REPO_URL   git URL of the config repo (use $PWD to test locally)
#   INSTALL_SH_URL     URL of this script (only used for piped re-exec)
#   CURL_OPTS          extra curl flags (default -fsSL)
#   KEEP_GIT=0         strip .git from the cloned config
#   ALLOW_MNT_HOME=1   permit installing with HOME under /mnt/c
#   USE_BREW=1          force Homebrew for packages on Linux/WSL
#   SKIP_CA_PREFLIGHT=1 skip the WSL TLS-trust check
#
set -Eeuo pipefail

REPO_URL="${INSTALL_REPO_URL:-https://github.com/Ye-Myint-Oo/neovim.git}"
SELF_URL="${INSTALL_SH_URL:-https://raw.githubusercontent.com/Ye-Myint-Oo/neovim/main/install.sh}"
CURL_OPTS="${CURL_OPTS:--fsSL}"
KEEP_GIT="${KEEP_GIT:-1}"

# ------------------------------------------------------------------ output
if [ -t 1 ]; then
  B=$'\033[1m'; BL=$'\033[34m'; GR=$'\033[32m'; YE=$'\033[33m'; RD=$'\033[31m'; R=$'\033[0m'
else
  B=""; BL=""; GR=""; YE=""; RD=""; R=""
fi
log()  { printf '%s==>%s %s\n' "$BL" "$R" "$*"; }
ok()   { printf '%s  ok%s %s\n' "$GR" "$R" "$*"; }
warn() { printf '%swarn%s %s\n' "$YE" "$R" "$*" >&2; }
die()  { printf '%s err%s %s\n' "$RD" "$R" "$*" >&2; exit 1; }

# run privileged commands as root directly (containers) or via sudo
if [ "$(id -u)" -eq 0 ]; then
  SUDO=""
elif command -v sudo >/dev/null 2>&1; then
  SUDO="sudo"
else
  SUDO=""
fi

# append a line to a file unless already present (idempotent)
add_line() { # file line
  [ -f "$1" ] || : > "$1"
  grep -qxF "$2" "$1" 2>/dev/null || printf '\n%s\n' "$2" >> "$1"
}

# ------------------------------------------------- 0. re-exec if piped in
# `curl | bash` makes bash read the script from stdin, so any child process
# that consumes stdin destroys the rest of the script. Re-download to a file
# and re-run with the terminal as stdin so prompts and sudo work.
# When the script exists on disk we were NOT piped in — never re-download.
SCRIPT_PATH="${BASH_SOURCE[0]:-}"
IS_PIPED=0
[ -t 0 ] || [ -f "$SCRIPT_PATH" ] || IS_PIPED=1

if [ "$IS_PIPED" = 1 ] && [ -z "${INSTALL_SH_REEXEC:-}" ] && [ -r /dev/tty ]; then
  if "$(command -v curl)" $CURL_OPTS "$SELF_URL" -o "/tmp/nvim-install.$$" 2>/dev/null; then
    log "Piped mode detected — re-running from /tmp/nvim-install.$$ so prompts work"
    rc=0
    INSTALL_SH_REEXEC=1 bash "/tmp/nvim-install.$$" < /dev/tty || rc=$?
    rm -f "/tmp/nvim-install.$$"
    exit "$rc"
  fi
  rm -f "/tmp/nvim-install.$$"
  warn "Could not re-download installer; continuing with piped stdin (no prompts)"
fi

# ------------------------------------------------------- 1. OS detection
ARCH="$(uname -m)"
IS_WSL=0
WSL_VER=""

case "$(uname -s)" in
  Darwin) OS=macos ;;
  Linux)  OS=linux ;;
  MINGW*|MSYS*|CYGWIN*|Windows_NT)
          die "Windows is not supported. Install WSL2 and run this inside it." ;;
  *)      die "Unsupported OS: $(uname -s) (macOS, Linux, WSL2 only)" ;;
esac

if [ "$OS" = linux ] && { [ -n "${WSL_DISTRO_NAME:-}" ] || grep -qi microsoft /proc/version 2>/dev/null; }; then
  IS_WSL=1
  case "$(uname -r)" in
    *WSL2*|*wsl2*) WSL_VER=2 ;;
    *)             WSL_VER=1 ;;
  esac
  log "Detected WSL$WSL_VER (${WSL_DISTRO_NAME:-unknown distro})"
  [ "$WSL_VER" = 1 ] && die "WSL1 is unsupported — Homebrew only works reliably on WSL2. Run 'wsl --set-version <distro> 2' in PowerShell, then re-run."
fi

# Native-filesystem HOME keeps git/nvim fast; /mnt/c is ~10x slower and breaks perms
if [ "$IS_WSL" = 1 ] && [ "${HOME#/mnt/}" != "$HOME" ]; then
  warn "HOME is on a Windows drive ($HOME)."
  warn "Neovim/LSP will be very slow and git permissions may misbehave."
  [ "${ALLOW_MNT_HOME:-0}" = 1 ] || die "Aborting. Move to the Linux filesystem, or set ALLOW_MNT_HOME=1 to override."
fi

log "Detected $OS ($ARCH)"

# ------------------------------------- 1b. TLS-trust preflight (WSL only)
# A TLS-inspecting proxy (Zscaler/Netskope/corp gateway) re-signs HTTPS with a
# root CA that lives only in the Windows store. WSL does not read that store,
# so ghcr.io / formulae.brew.sh fail verification while plain github.com may
# still work. Detect it early instead of failing halfway through brew.
if [ "$IS_WSL" = 1 ] && [ "${SKIP_CA_PREFLIGHT:-0}" != 1 ]; then
  if ! curl -fsSI --max-time 8 https://ghcr.io >/dev/null 2>&1; then
    warn "ghcr.io is not verifiable — likely behind a TLS-inspecting proxy."
    warn "Repair the CA store once, then re-run:"
    warn "  powershell.exe ... dump Root store -> /usr/local/share/ca-certificates/ -> update-ca-certificates"
    warn "Continuing: Linux packages do not need ghcr.io, so this install can still succeed."
  else
    ok "TLS trust OK (ghcr.io reachable)"
  fi
fi

# ------------------------------------------------------ 2. prerequisites
ensure_prereqs() {
  local missing="" p
  for p in curl git; do
    command -v "$p" >/dev/null 2>&1 || missing="$missing $p"
  done
  if [ "$OS" = linux ] && ! command -v unzip >/dev/null 2>&1; then
    missing="$missing unzip"
  fi
  [ -z "$missing" ] && { ok "base prerequisites present"; return 0; }

  log "Installing prerequisites:$missing"
  if [ "$OS" = macos ]; then
    if ! xcode-select -p >/dev/null 2>&1; then
      warn "Xcode Command Line Tools missing — accept the system dialog, then re-run."
      xcode-select --install || true
      die "Re-run this installer once CLT finishes installing."
    fi
  elif   command -v apt-get >/dev/null 2>&1; then $SUDO apt-get update -y && $SUDO env DEBIAN_FRONTEND=noninteractive apt-get install -y $missing
  elif   command -v dnf     >/dev/null 2>&1; then $SUDO dnf install -y $missing
  elif   command -v yum     >/dev/null 2>&1; then $SUDO yum install -y $missing
  elif   command -v pacman  >/dev/null 2>&1; then $SUDO pacman -Sy --noconfirm $missing
  elif   command -v apk     >/dev/null 2>&1; then $SUDO apk add --no-cache $missing
  else die "No supported package manager to install:$missing"
  fi
  ok "prerequisites installed"
}
ensure_prereqs

# --------------------------------------------------------- 3. Homebrew
# Linux/WSL2 always uses the native package manager. Homebrew on Linux is only
# a fallback, and a half-installed brew (very common behind a TLS-inspecting
# proxy that blocks ghcr.io) would otherwise claim every package and fail all
# of them — while skipping apt entirely.
find_brew() {
  local c
  for c in "$(command -v brew 2>/dev/null || true)" \
           /opt/homebrew/bin/brew /usr/local/bin/brew \
           /home/linuxbrew/.linuxbrew/bin/brew /var/home/linuxbrew/.linuxbrew/bin/brew; do
    [ -n "$c" ] && [ -x "$c" ] && { printf '%s' "$c"; return 0; }
  done
  return 1
}

# brew can exist and still be unusable (missing portable ruby / stale API cache)
brew_usable() { "$1" list --formula >/dev/null 2>&1; }

BREW_BIN=""
USE_BREW=0

if [ "$OS" = macos ]; then
  BREW_BIN="$(find_brew || true)"
  if [ -z "$BREW_BIN" ]; then
    log "Installing Homebrew (may ask for your password)"
    if ! NONINTERACTIVE=1 /bin/bash -c \
        "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"; then
      warn "Homebrew install failed"
    fi
    BREW_BIN="$(find_brew || true)"
  fi

  if [ -n "$BREW_BIN" ] && brew_usable "$BREW_BIN"; then
    USE_BREW=1
    eval "$("$BREW_BIN" shellenv)"
    brew_line="eval \"\$($BREW_BIN shellenv)\""
    case "${SHELL##*/}" in
      # zshrc (linked from this repo) already runs brew shellenv; only touch .zprofile
      zsh)  add_line "$HOME/.zprofile" "$brew_line" ;;
      bash) add_line "$HOME/.bash_profile" "$brew_line"; add_line "$HOME/.bashrc" "$brew_line" ;;
      *)    add_line "$HOME/.profile" "$brew_line" ;;
    esac
    ok "Homebrew: $BREW_BIN"
    ok "Homebrew added to PATH in shell rc files"
  else
    warn "Homebrew is missing or broken on macOS — falling back to release binaries"
    [ -n "$BREW_BIN" ] && warn "($BREW_BIN exists but is not functional)"
  fi
else
  if [ -n "$(find_brew || true)" ]; then
    if [ "${USE_BREW:-0}" = 1 ]; then
      BREW_BIN="$(find_brew || true)"
      if brew_usable "$BREW_BIN"; then
        USE_BREW=1
        eval "$("$BREW_BIN" shellenv)"
        ok "Using existing Homebrew by request: $BREW_BIN"
      else
        USE_BREW=0
        warn "USE_BREW=1 requested but brew is not functional — using native packages"
      fi
    else
      warn "Homebrew present but ignored: Linux/WSL uses the native package manager"
      warn "(set USE_BREW=1 to opt in)"
    fi
  fi
  if [ "$USE_BREW" != 1 ]; then
    ok "Package source: native ($( . /etc/os-release 2>/dev/null && printf '%s' "${PRETTY_NAME:-linux}" ))"
  fi
fi

# -------------------------------------- binary installers (Linux fallback)
github_latest_tag() { # repo -> version without leading v (portable, no grep -P)
  curl -fsSL "https://api.github.com/repos/$1/releases/latest" \
    | sed -nE 's/.*"tag_name": *"v?([^"]+)".*/\1/p' | head -n1
}

install_lazygit_binary() {
  if command -v lazygit >/dev/null 2>&1; then ok "lazygit present"; return 0; fi
  log "Installing lazygit from GitHub release"
  local v a t
  case "$ARCH" in
    x86_64|amd64)  a=x86_64 ;;
    aarch64|arm64) a=arm64 ;;
    *) warn "unsupported arch for lazygit: $ARCH"; return 1 ;;
  esac
  v="$(github_latest_tag jesseduffield/lazygit || true)"
  [ -n "$v" ] || { warn "could not resolve lazygit version"; return 1; }
  t="$(mktemp -d)"
  if ! curl -fsSL "https://github.com/jesseduffield/lazygit/releases/download/v${v}/lazygit_${v}_linux_${a}.tar.gz" \
        -o "$t/lg.tgz" 2>/dev/null; then
    # older releases used capitalised Linux_<arch>
    curl -fsSL "https://github.com/jesseduffield/lazygit/releases/download/v${v}/lazygit_${v}_Linux_${a}.tar.gz" \
      -o "$t/lg.tgz" || { rm -rf "$t"; return 1; }
  fi
  tar -xzf "$t/lg.tgz" -C "$t" lazygit || { rm -rf "$t"; return 1; }
  $SUDO install -m 0755 "$t/lazygit" /usr/local/bin/lazygit && ok "lazygit $v"
  rm -rf "$t"
}

install_treesitter_binary() {
  if command -v tree-sitter >/dev/null 2>&1; then ok "tree-sitter present"; return 0; fi
  log "Installing tree-sitter-cli from GitHub release"
  local a t
  case "$ARCH" in
    x86_64|amd64)  a=x64 ;;
    aarch64|arm64) a=arm64 ;;
    *) warn "unsupported arch for tree-sitter-cli: $ARCH"; return 1 ;;
  esac
  command -v unzip >/dev/null 2>&1 || { warn "unzip missing; skipping tree-sitter-cli"; return 1; }
  t="$(mktemp -d)"
  curl -fsSL "https://github.com/tree-sitter/tree-sitter/releases/latest/download/tree-sitter-cli-linux-${a}.zip" \
    -o "$t/ts.zip" || { rm -rf "$t"; return 1; }
  unzip -q -o "$t/ts.zip" -d "$t" || { rm -rf "$t"; return 1; }
  chmod +x "$t/tree-sitter"
  $SUDO install -m 0755 "$t/tree-sitter" /usr/local/bin/tree-sitter && ok "tree-sitter-cli"
  rm -rf "$t"
}

install_gitleaks_binary() {
  if command -v gitleaks >/dev/null 2>&1; then ok "gitleaks present"; return 0; fi
  log "Installing gitleaks from GitHub release"
  local a t v
  case "$ARCH" in
    x86_64|amd64)  a=x64 ;;
    aarch64|arm64) a=arm64 ;;
    *) warn "unsupported arch for gitleaks: $ARCH"; return 1 ;;
  esac
  v="$(github_latest_tag gitleaks/gitleaks || true)"
  [ -n "$v" ] || { warn "could not resolve gitleaks version"; return 1; }
  t="$(mktemp -d)"
  if curl -fsSL "https://github.com/gitleaks/gitleaks/releases/download/v${v}/gitleaks_${v}_linux_${a}.tar.gz" -o "$t/g.tgz" \
     && tar -xzf "$t/g.tgz" -C "$t" gitleaks; then
    $SUDO install -m 0755 "$t/gitleaks" /usr/local/bin/gitleaks && ok "gitleaks $v"
  else
    warn "gitleaks download failed"
    rm -rf "$t"
    return 1
  fi
  rm -rf "$t"
}

# ------------------------------------------------------- 5. CLI packages
PKGS="neovim tmux git ripgrep fd fzf lazygit tree-sitter-cli zsh zoxide bat stow gitleaks starship"
FAILED=""

if [ "$USE_BREW" = 1 ]; then
  log "Installing packages via Homebrew"
  for p in $PKGS; do
    if "$BREW_BIN" list --formula "$p" >/dev/null 2>&1; then ok "$p (already installed)"; continue; fi
    if "$BREW_BIN" install "$p" >/dev/null 2>&1; then ok "$p"; else
      warn "$p failed via Homebrew"; FAILED="$FAILED $p"
    fi
  done
else
  log "Installing packages via native package manager"
  # Install one package at a time so one unavailable package doesn't abort all.
  native_install() { # pm pkg...
    local pm="$1" p
    shift
    for p in "$@"; do
      if case "$pm" in
        apt)    $SUDO env DEBIAN_FRONTEND=noninteractive apt-get install -y "$p" >/dev/null 2>&1 ;;
        dnf)    $SUDO dnf install -y "$p" >/dev/null 2>&1 ;;
        yum)    $SUDO yum install -y "$p" >/dev/null 2>&1 ;;
        pacman) $SUDO pacman -S --noconfirm --needed "$p" >/dev/null 2>&1 ;;
        apk)    $SUDO apk add --no-cache "$p" >/dev/null 2>&1 ;;
        *)      false ;;
      esac; then
        ok "$p"
      else
        warn "$p failed via $pm"
        FAILED="$FAILED $p"
      fi
    done
  }

  if command -v apt-get >/dev/null 2>&1; then
    $SUDO apt-get update -y >/dev/null 2>&1 || warn "apt-get update failed (TLS trust?)"
    native_install apt build-essential unzip neovim tmux git ripgrep fd-find fzf zsh zoxide bat stow
    # Debian/Ubuntu ship the fd binary as `fdfind` and bat as `batcat`
    mkdir -p "$HOME/.local/bin"
    if command -v fdfind >/dev/null 2>&1 && ! command -v fd >/dev/null 2>&1; then
      ln -sf "$(command -v fdfind)" "$HOME/.local/bin/fd"
      add_line "$HOME/.bashrc" 'export PATH="$HOME/.local/bin:$PATH"'
      ok "fdfind -> ~/.local/bin/fd"
    fi
    if command -v batcat >/dev/null 2>&1 && ! command -v bat >/dev/null 2>&1; then
      ln -sf "$(command -v batcat)" "$HOME/.local/bin/bat"
      ok "batcat -> ~/.local/bin/bat"
    fi
    command -v lazygit >/dev/null 2>&1 || $SUDO apt-get install -y lazygit >/dev/null 2>&1 || true
    install_lazygit_binary    || FAILED="$FAILED lazygit"
    install_treesitter_binary || FAILED="$FAILED tree-sitter-cli"
    install_gitleaks_binary   || FAILED="$FAILED gitleaks"
  elif command -v dnf >/dev/null 2>&1; then
    native_install dnf gcc gcc-c++ make unzip neovim tmux git ripgrep fd-find fzf zsh zoxide bat stow
    install_lazygit_binary    || FAILED="$FAILED lazygit"
    install_treesitter_binary || FAILED="$FAILED tree-sitter-cli"
    install_gitleaks_binary   || FAILED="$FAILED gitleaks"
  elif command -v yum >/dev/null 2>&1; then
    native_install yum gcc gcc-c++ make unzip neovim tmux git ripgrep fd-find fzf zsh zoxide bat stow
    install_lazygit_binary    || FAILED="$FAILED lazygit"
    install_treesitter_binary || FAILED="$FAILED tree-sitter-cli"
    install_gitleaks_binary   || FAILED="$FAILED gitleaks"
  elif command -v pacman >/dev/null 2>&1; then
    $SUDO pacman -Sy --noconfirm >/dev/null 2>&1 || true
    native_install pacman base-devel unzip neovim tmux git ripgrep fd fzf lazygit tree-sitter-cli zsh zoxide bat stow
    install_lazygit_binary    || FAILED="$FAILED lazygit"
    install_treesitter_binary || FAILED="$FAILED tree-sitter-cli"
    install_gitleaks_binary   || FAILED="$FAILED gitleaks"
  elif command -v apk >/dev/null 2>&1; then
    $SUDO apk update >/dev/null 2>&1 || true
    native_install apk bash build-base unzip neovim tmux git curl ripgrep fd fzf zsh zoxide bat stow lazygit tree-sitter-cli gitleaks
    install_lazygit_binary    || FAILED="$FAILED lazygit"
    install_treesitter_binary || FAILED="$FAILED tree-sitter-cli"
    install_gitleaks_binary   || FAILED="$FAILED gitleaks"
  else
    warn "Unknown package manager — install manually: $PKGS"
    FAILED="$FAILED $PKGS"
  fi
fi

# ----------------------------------- 5b. Starship prompt (fallback installer)
if ! command -v starship >/dev/null 2>&1; then
  log "Installing Starship prompt"
  mkdir -p "$HOME/.local/bin"
  if curl $CURL_OPTS https://starship.rs/install.sh | sh -s -- -y --bin-dir "$HOME/.local/bin"; then
    ok "Starship installed to $HOME/.local/bin"
  else
    warn "Starship install failed — install manually: https://starship.rs"
    FAILED="$FAILED starship"
  fi
fi

# ----------------------------------- 6. Neovim >= 0.11.2 (LazyVim floor)
nvim_ver() {
  nvim --version 2>/dev/null | head -n1 | sed -E 's/^NVIM v?([0-9]+\.[0-9]+\.[0-9]+).*/\1/' || true
}

ver_ge() { # HAVE NEED -> 0 if HAVE >= NEED
  local -a have need
  local i hx ny
  IFS=. read -r -a have <<< "${1%%-*}"
  IFS=. read -r -a need <<< "${2%%-*}"
  for i in 0 1 2; do
    hx="${have[$i]:-0}"; ny="${need[$i]:-0}"
    hx="${hx:-0}"; ny="${ny:-0}"
    if (( hx > ny )); then return 0; fi
    if (( hx < ny )); then return 1; fi
  done
  return 0
}

ensure_neovim() {
  local need=0.11.2 cur dir tmp asset root
  cur="$(nvim_ver || true)"
  if [ -n "$cur" ] && ver_ge "$cur" "$need"; then
    ok "Neovim $cur (>= $need)"; return 0
  fi
  warn "Neovim ${cur:-absent} is below LazyVim's $need floor — installing official tarball"

  dir="$HOME/.local/opt/nvim"
  tmp="$(mktemp -d)"
  : > "$tmp/n.tgz"
  if [ "$OS" = macos ]; then
    case "$ARCH" in
      arm64|aarch64) asset="nvim-macos-arm64.tar.gz" ;;
      *)             asset="nvim-macos-x86_64.tar.gz" ;;
    esac
    curl -fL "https://github.com/neovim/neovim/releases/latest/download/$asset" -o "$tmp/n.tgz" 2>/dev/null || true
  else
    for asset in nvim-linux-x86_64.tar.gz nvim-linux64.tar.gz; do
      case "$ARCH" in
        aarch64|arm64) asset="${asset/x86_64/arm64}" ;;
      esac
      if curl -fL "https://github.com/neovim/neovim/releases/latest/download/$asset" -o "$tmp/n.tgz" 2>/dev/null; then
        break
      fi
    done
  fi
  [ -s "$tmp/n.tgz" ] || { rm -rf "$tmp"; die "Neovim tarball download failed"; }
  tar -xzf "$tmp/n.tgz" -C "$tmp"
  root="$(find "$tmp" -maxdepth 1 -type d -name 'nvim-*' | head -n1)"
  [ -n "$root" ] || { rm -rf "$tmp"; die "Neovim tarball unpack failed"; }
  rm -rf "$dir"; mkdir -p "$(dirname "$dir")" "$HOME/.local/bin"
  mv "$root" "$dir"
  ln -sf "$dir/bin/nvim" "$HOME/.local/bin/nvim"
  rm -rf "$tmp"

  # PATH first, THEN report — otherwise `nvim --version` finds nothing
  case ":$PATH:" in
    *":$HOME/.local/bin:"*) : ;;
    *) PATH="$HOME/.local/bin:$PATH" ;;
  esac
  export PATH
  hash -r 2>/dev/null || true

  ok "Neovim $(nvim_ver) installed to $dir"

  # zsh gets ~/.local/bin from the repo zshrc; only patch bash here
  if [ "${SHELL##*/}" != zsh ]; then
    add_line "$HOME/.bashrc" 'export PATH="$HOME/.local/bin:$PATH"'
  fi
}
ensure_neovim

# ---------------------------- 7. Neovim config (this repo IS the LazyVim dist)
NVIM_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/nvim"
DATA_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/nvim"

if [ -d "$NVIM_DIR" ] && [ ! -L "$NVIM_DIR" ]; then
  backup="$NVIM_DIR.bak.$(date +%Y%m%d-%H%M%S)"
  log "Existing config found — backing up to $backup"
  mv "$NVIM_DIR" "$backup"
  [ -d "$DATA_DIR" ] && mv "$DATA_DIR" "$DATA_DIR.bak.$(date +%Y%m%d-%H%M%S)" || true
fi

log "Cloning Neovim config from $REPO_URL"
git clone --depth 1 "$REPO_URL" "$NVIM_DIR"

if [ "$KEEP_GIT" = 1 ]; then
  ok "Kept .git — update later with: git -C ~/.config/nvim pull"
else
  rm -rf "$NVIM_DIR/.git"
  ok "Removed .git"
fi

# Enable tracked pre-commit secret detection (gitleaks) for this repo
if [ -d "$NVIM_DIR/.git" ]; then
  git -C "$NVIM_DIR" config core.hooksPath .githooks || true
  ok "Secret detection pre-commit hook enabled (gitleaks)"
fi

# ------------------------------------ 8. WSL clipboard bridge (WSL2 only)
if [ "$IS_WSL" = 1 ]; then
  if ! command -v win32yank >/dev/null 2>&1 && ! command -v win32yank.exe >/dev/null 2>&1; then
    log "Installing win32yank (WSL <-> Windows clipboard bridge)"
    t="$(mktemp -d)"
    if curl -fsSL https://github.com/equalsraf/win32yank/releases/latest/download/win32yank-x64.zip -o "$t/w.zip" \
       && unzip -q -o "$t/w.zip" -d "$t"; then
      chmod +x "$t/win32yank.exe"
      $SUDO install -m 0755 "$t/win32yank.exe" /usr/local/bin/win32yank.exe && ok "win32yank"
    else
      warn "win32yank download failed — clipboard will not reach Windows"
    fi
    rm -rf "$t"
  else
    ok "win32yank present"
  fi

  # untracked plugin spec file -> survives `git pull` without conflicts
  WSL_SPEC="$NVIM_DIR/lua/plugins/wsl-clipboard.lua"
  if [ ! -f "$WSL_SPEC" ]; then
    mkdir -p "$(dirname "$WSL_SPEC")"
    cat > "$WSL_SPEC" <<'LUA'
-- Auto-generated by install.sh: route the clipboard through win32yank.
return {
  {
    "wsl-clipboard",
    virtual = true,
    init = function()
      if vim.fn.has("wsl") ~= 1 or vim.fn.executable("win32yank.exe") ~= 1 then return end
      vim.g.clipboard = {
        name = "win32yank-wsl",
        copy  = { ["+"] = "win32yank.exe -i --crlf", ["*"] = "win32yank.exe -i --crlf" },
        paste = { ["+"] = "win32yank.exe -o --lf",  ["*"] = "win32yank.exe -o --lf" },
        cache_enabled = 0,
      }
      vim.opt.clipboard = "unnamedplus"
    end,
  },
}
LUA
    ok "WSL clipboard spec written to $WSL_SPEC"
  else
    ok "WSL clipboard spec already present"
  fi
fi

# ------------------------------------------------------- 9. tmux config
TMUX_SRC=""
[ -f "$NVIM_DIR/tmux.conf" ] && TMUX_SRC="$NVIM_DIR/tmux.conf"
[ -f "$NVIM_DIR/tmux/tmux.conf" ] && TMUX_SRC="$NVIM_DIR/tmux/tmux.conf"
if [ -n "$TMUX_SRC" ]; then
  mkdir -p "$HOME/.config/tmux"
  if [ -e "$HOME/.tmux.conf" ] && [ ! -L "$HOME/.tmux.conf" ]; then
    backup="$HOME/.tmux.conf.bak.$(date +%Y%m%d-%H%M%S)"
    log "Existing ~/.tmux.conf found — backing up to $backup"
    mv "$HOME/.tmux.conf" "$backup"
  fi
  if [ -e "$HOME/.config/tmux/tmux.conf" ] && [ ! -L "$HOME/.config/tmux/tmux.conf" ]; then
    backup="$HOME/.config/tmux/tmux.conf.bak.$(date +%Y%m%d-%H%M%S)"
    log "Existing ~/.config/tmux/tmux.conf found — backing up to $backup"
    mv "$HOME/.config/tmux/tmux.conf" "$backup"
  fi
  ln -sf "$TMUX_SRC" "$HOME/.config/tmux/tmux.conf"
  ln -sf "$TMUX_SRC" "$HOME/.tmux.conf" # tmux prefers ~/.tmux.conf over the XDG path
  ok "Linked tmux config -> $TMUX_SRC"
else
  warn "No tmux.conf in repo (add one at the repo root to have it linked)"
fi

# -------------------------------------------------- 9b. tmux plugin manager
if command -v tmux >/dev/null 2>&1 && [ -n "$TMUX_SRC" ]; then
  if [ ! -d "$HOME/.tmux/plugins/tpm" ]; then
    log "Installing tmux plugin manager (TPM)"
    git clone --depth 1 https://github.com/tmux-plugins/tpm "$HOME/.tmux/plugins/tpm" >/dev/null 2>&1 \
      && ok "TPM cloned" || warn "TPM clone failed"
  else
    ok "TPM present"
  fi
  if [ -x "$HOME/.tmux/plugins/tpm/bin/install_plugins" ]; then
    "$HOME/.tmux/plugins/tpm/bin/install_plugins" >/dev/null 2>&1 \
      && ok "tmux plugins installed" || warn "tmux plugins: run prefix + I inside tmux"
  fi
fi

# ------------------------------------------- 9c. zsh config & git settings
ZSHRC_SRC="$NVIM_DIR/zshrc"
if [ -f "$ZSHRC_SRC" ]; then
  if [ -e "$HOME/.zshrc" ] && [ ! -L "$HOME/.zshrc" ]; then
    backup="$HOME/.zshrc.bak.$(date +%Y%m%d-%H%M%S)"
    log "Existing ~/.zshrc found — backing up to $backup"
    mv "$HOME/.zshrc" "$backup"
  fi
  ln -sf "$ZSHRC_SRC" "$HOME/.zshrc"
  ok "Linked ~/.zshrc -> $ZSHRC_SRC"
fi

# Make zsh the default login shell (macOS and Linux)
ZSH_BIN="$(command -v zsh 2>/dev/null || true)"
if [ -z "$ZSH_BIN" ]; then
  warn "zsh not found — skipping default shell change"
  FAILED="$FAILED zsh"
else
  cur_shell=""
  if [ "$OS" = macos ]; then
    cur_shell="$(dscl . -read "/Users/$(id -un)" UserShell 2>/dev/null | awk '{print $2}' || true)"
  else
    cur_shell="$(getent passwd "$(id -un)" 2>/dev/null | awk -F: '{print $7}' || true)"
  fi
  [ -n "$cur_shell" ] || cur_shell="${SHELL:-}"
  if [ "${cur_shell##*/}" = zsh ]; then
    ok "Default shell already zsh ($cur_shell)"
  else
    # ensure zsh is listed as a valid login shell
    if ! grep -qxF "$ZSH_BIN" /etc/shells 2>/dev/null; then
      printf '%s\n' "$ZSH_BIN" | $SUDO tee -a /etc/shells >/dev/null || true
    fi
    changed=0
    if [ "$(id -u)" -eq 0 ]; then
      chsh -s "$ZSH_BIN" "$(id -un)" >/dev/null 2>&1 && changed=1 || true
    elif [ -n "$SUDO" ]; then
      $SUDO chsh -s "$ZSH_BIN" "$(id -un)" >/dev/null 2>&1 && changed=1 || true
    fi
    if [ "$changed" != 1 ]; then
      chsh -s "$ZSH_BIN" >/dev/null 2>&1 && changed=1 || true
    fi
    if [ "$changed" = 1 ]; then
      ok "Default shell changed to $ZSH_BIN (log out/in to apply)"
    else
      warn "Could not change default shell automatically — run: chsh -s \"$ZSH_BIN\""
    fi
  fi
fi

STARSHIP_SRC="$NVIM_DIR/starship.toml"
if [ -f "$STARSHIP_SRC" ]; then
  mkdir -p "$HOME/.config"
  if [ -e "$HOME/.config/starship.toml" ] && [ ! -L "$HOME/.config/starship.toml" ]; then
    backup="$HOME/.config/starship.toml.bak.$(date +%Y%m%d-%H%M%S)"
    log "Existing starship.toml found — backing up to $backup"
    mv "$HOME/.config/starship.toml" "$backup"
  fi
  ln -sf "$STARSHIP_SRC" "$HOME/.config/starship.toml"
  ok "Linked ~/.config/starship.toml -> $STARSHIP_SRC"
fi

# Git defaults + SSH commit signing ("Verified" badge on GitHub)
if command -v git >/dev/null 2>&1; then
  if [ -f "$HOME/.gitconfig" ]; then
    cp -p "$HOME/.gitconfig" "$HOME/.gitconfig.bak.$(date +%Y%m%d-%H%M%S)" 2>/dev/null || true
  fi
  git config --global init.defaultBranch main || true
  if [ -f "$HOME/.ssh/id_ed25519.pub" ]; then
    git config --global gpg.format ssh
    git config --global user.signingkey "$HOME/.ssh/id_ed25519.pub"
    git config --global commit.gpgsign true
    git config --global tag.gpgsign true
    ok "Git defaults + SSH commit signing configured"
    ok "Add ~/.ssh/id_ed25519.pub as a signing key in GitHub Settings → SSH and GPG keys"
  else
    warn "No ~/.ssh/id_ed25519.pub — skipping git SSH signing config"
  fi
fi

# ------------------------------------------- 10. pre-install Neovim plugins
if command -v nvim >/dev/null 2>&1; then
  log "Syncing LazyVim plugins (headless)"
  nvim --headless "+Lazy! restore" +qa >/dev/null 2>&1 || warn "lockfile restore skipped"
  nvim --headless "+Lazy! sync" +qa >/dev/null 2>&1 || warn "plugin sync had errors — open nvim and run :Lazy"
  ok "Plugins synced"
else
  warn "nvim not on PATH — open a new terminal and run: nvim --headless '+Lazy! sync' +qa"
fi

# ----------------------------------------------------------- 11. summary
echo
printf '%sDone.%s\n' "$B" "$R"
[ -n "$FAILED" ] && warn "These still need manual install:$FAILED"
if [ "$IS_WSL" = 1 ]; then
  printf '\nWSL tips (run in PowerShell, not Linux):\n  winget install --id DEVCOM.JetBrainsMonoNerdFont\n'
fi
cat <<'EOF'

Next steps:
  1. Log out and back in (or open a NEW terminal) so zsh + PATH changes apply
  2. tmux          # start tmux (default prefix C-b); press prefix + I if plugins are missing
  3. nvim          # LazyVim finishes installing plugins on first launch
  4. :LazyHealth   # verify everything is wired up

Update later:
  git -C ~/.config/nvim pull && nvim --headless "+Lazy! sync" +qa

If language servers fail with certificate errors (TLS-inspecting proxy):
  CA=/etc/ssl/certs/ca-certificates.crt
  [ -r "$CA" ] && export SSL_CERT_FILE="$CA" REQUESTS_CA_BUNDLE="$CA" \
                          NODE_EXTRA_CA_CERTS="$CA" CURL_CA_BUNDLE="$CA"
EOF
