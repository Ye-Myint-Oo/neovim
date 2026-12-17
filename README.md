# My Neovim Developer Environment

One repo that sets up my terminal coding environment on a new **macOS** or **Linux** computer:

- **Neovim** (with LazyVim) — the code editor
- **Zsh + Zinit + Starship** — the shell, shell plugins, and prompt
- **tmux** — terminal window/session manager
- **gitleaks** — automatic secret scanner for git commits

`install.sh` installs the tools and links these config files into the right places, so every new machine feels the same.

---

## Plain-English glossary (for juniors)

| Thing | What it is | Simple analogy |
|---|---|---|
| **Terminal** | A text window where you type commands | The front door of your computer |
| **Shell (Zsh)** | The program that reads your commands and runs them | The translator between you and the OS |
| **Zinit** | Plugin manager for Zsh | An app store for shell plugins |
| **Starship** | Prompt (the text before your cursor) | The dashboard showing folder, git branch, and status |
| **Neovim (nvim)** | A terminal-based code editor | VS Code, but inside the terminal |
| **LazyVim** | A pre-configured Neovim starter pack | A curated bundle of editor plugins |
| **lazy.nvim** | Plugin manager used by LazyVim | Installs/updates editor plugins |
| **Mason** | Language server installer for Neovim | Installs code intelligence tools |
| **Treesitter** | Syntax parser for Neovim | Gives the editor deeper understanding of code |
| **which-key** | Shows available keybindings as you type | A helpful popup menu of shortcuts |
| **tmux** | Terminal multiplexer: tabs, panes, sessions | A window manager inside your terminal |
| **gitleaks** | Secret scanner that runs before each `git commit` | A security guard checking for leaked passwords/keys |
| **git** | Version control | A time machine for your files |

---

## Requirements

- **macOS** (Intel or Apple Silicon) with command-line tools, **or**
- **Linux** with one of: `apt` (Ubuntu/Debian), `dnf` (Fedora), `yum`, `pacman` (Arch), `apk` (Alpine), or **WSL2** on Windows
- Internet connection
- Your computer password (for `sudo` when installing packages / changing shell)

---

## Quick install (new computer)

> Always inspect scripts before running them.

```bash
# 1. Download the installer so you can read it first
curl -fsSL https://raw.githubusercontent.com/Ye-Myint-Oo/neovim/main/install.sh -o /tmp/neovim-install.sh

# 2. Read it (press q to quit)
less /tmp/neovim-install.sh

# 3. Run it
bash /tmp/neovim-install.sh
```

Or, if you already trust the repo:

```bash
curl -fsSL https://raw.githubusercontent.com/Ye-Myint-Oo/neovim/main/install.sh | bash
```

During setup you may be asked for your password for `sudo` (to install packages and change your login shell to Zsh).

After it finishes:

1. **Log out and log back in** (or open a new terminal) so Zsh and PATH changes apply.
2. Open tmux with `tmux` if you want tmux plugins installed; press `Ctrl-b` then `I` if plugins are missing.
3. Run `nvim` once — LazyVim finishes installing plugins on first launch.
4. Inside Neovim run `:LazyHealth` to verify everything works.

---

## What `install.sh` does

1. Detects your OS/architecture (macOS, Linux, WSL2).
2. Installs **Homebrew** on macOS if needed (Linux uses the native package manager; set `USE_BREW=1` to force Homebrew on Linux/WSL).
3. Installs CLI tools: `neovim`, `tmux`, `git`, `ripgrep`, `fd`, `fzf`, `lazygit`, `tree-sitter-cli`, `zsh`, `zoxide`, `bat`, `stow`, `gitleaks`, `starship`.
4. Clones this repo into `~/.config/nvim` (LazyVim config).
5. Links config files into your home folder:
   - `~/.zshrc` → repo `zshrc` (Zinit + plugins + Starship)
   - `~/.tmux.conf` and `~/.config/tmux/tmux.conf` → repo `tmux.conf`
   - `~/.config/starship.toml` → repo `starship.toml`
6. Changes your default login shell to **Zsh**.
7. Sets git defaults (`init.defaultBranch main`) and SSH commit signing if `~/.ssh/id_ed25519.pub` exists.
8. Installs the tmux plugin manager (TPM) and tmux plugins.
9. Downloads Neovim plugins from `lazy-lock.json`.
10. Enables the **gitleaks pre-commit hook** for this repo.

---

## Will it overwrite my existing setup?

It **replaces** existing config with this repo's config, but it **backs up** what it replaces instead of deleting it. Backups get a timestamp like `.bak.20261217-205557`.

| Existing item | What happens |
|---|---|
| `~/.config/nvim` | Moved to `~/.config/nvim.bak.<timestamp>`, then this repo is cloned |
| `~/.local/share/nvim` | Moved to `~/.local/share/nvim.bak.<timestamp>` (plugins re-installed fresh) |
| `~/.zshrc` | Moved to `~/.zshrc.bak.<timestamp>`, then symlinked to this repo's `zshrc` |
| `~/.tmux.conf` / `~/.config/tmux/tmux.conf` | Backed up, then symlinked to this repo's `tmux.conf` |
| `~/.config/starship.toml` | Backed up, then symlinked to this repo's `starship.toml` |
| `~/.gitconfig` | Backed up, then `init.defaultBranch`, SSH signing keys are set. Your `user.name`/`user.email` stay untouched |
| `~/.zprofile`, `~/.bashrc`, `~/.bash_profile` | Only missing PATH/Homebrew lines are appended |
| SSH keys, `~/.p10k.zsh` | Not touched |

If you had custom lines in your old `~/.zshrc` or `~/.tmux.conf`, open the `.bak.*` file and copy anything you still need into the repo files.

---

## Manual steps after setup

These are not stored in git (and shouldn't be):

```bash
# Set your git identity
git config --global user.name "Your Name"
git config --global user.email "you@example.com"

# Create an SSH key if you don't have one
ssh-keygen -t ed25519 -C "you@example.com"

# Add the public key to GitHub (Settings → SSH and GPG keys)
cat ~/.ssh/id_ed25519.pub

# Optional: add the same key as a "Signing Key" on GitHub so commits show "Verified"
```

If the installer could not change your shell automatically, run:

```bash
chsh -s "$(command -v zsh)"
```

Then log out and back in.

---

## Daily usage cheat sheet

### Neovim

| Action | How |
|---|---|
| Open a file | `nvim path/to/file` |
| See available shortcuts | Press `Space` and wait (which-key shows them) |
| Manage plugins | `:Lazy` |
| Manage language servers | `:Mason` |
| Check health | `:LazyHealth` |
| Learn Neovim basics | `:Tutor` |

### Zsh + Zinit

- **Autosuggestions**: start typing; press `→` to accept a gray suggestion.
- **Syntax highlighting**: commands turn green/red as you type.
- **fzf-tab**: press `Tab` for fuzzy file/command completion.
- **fzf history**: `Ctrl-R` searches past commands.
- **zoxide**: use `z folder-name` to jump to a frequently used directory.
- **bat**: `bat file` prints a file with syntax highlighting.

### tmux (default keybindings)

All keys use the default prefix **`Ctrl-b`**.

| Action | Keys |
|---|---|
| New window | `Ctrl-b` then `c` |
| Split vertically | `Ctrl-b` then `%` |
| Split horizontally | `Ctrl-b` then `"` |
| Move between panes | `Ctrl-b` then arrow keys |
| Detach (session keeps running) | `Ctrl-b` then `d` |
| Reattach | `tmux attach` |
| Install TPM plugins | `Ctrl-b` then `I` |

### Starship

- Config lives at `~/.config/starship.toml` (symlink to this repo's `starship.toml`).
- Edit `~/.config/nvim/starship.toml` in the repo, then save — changes apply on the next prompt.
- Test config with `starship print-config`.

### gitleaks (secret detection)

- Runs **automatically on every `git commit`** in this repo via `.githooks/pre-commit`.
- If it finds a secret (API key, token, private key), the commit is **blocked**. Remove the secret, re-stage the file, and commit again.
- Manual check of staged changes:
  ```bash
  gitleaks git --pre-commit --staged --config .gitleaks.toml
  ```
- Rules live in `.gitleaks.toml` (extends gitleaks' default ruleset).

---

## Updating your config

Edit files in this repo (they're symlinked to `$HOME`, so changes are live immediately):

```bash
cd ~/.config/nvim
# edit zshrc, tmux.conf, starship.toml, or lua/plugins/*.lua
git add -A
git commit -m "Update config"
git push
```

On another computer:

```bash
git -C ~/.config/nvim pull
nvim --headless "+Lazy! sync" +qa
```

---

## Repo structure

```text
~/.config/nvim/
├── init.lua              # Neovim entry point (loads LazyVim)
├── lua/
│   ├── config/           # LazyVim config (options, keymaps, autocmds, lazy)
│   └── plugins/          # Custom plugin specs (blink.cmp, codediff, harper)
├── zshrc                 # Zsh + Zinit + Starship (symlinked to ~/.zshrc)
├── tmux.conf             # tmux config (default keys + persistence)
├── starship.toml         # Starship prompt config
├── .githooks/pre-commit  # Runs gitleaks before each commit
├── .gitleaks.toml        # gitleaks rules
├── install.sh            # One-shot setup for macOS & Linux
├── lazy-lock.json        # Exact plugin versions
└── README.md
```

---

## Troubleshooting

| Problem | Fix |
|---|---|
| Shell is still bash | Run `chsh -s "$(command -v zsh)"`, then log out/in |
| `starship: command not found` | Open a new terminal; or `export PATH="$HOME/.local/bin:$PATH"` |
| Neovim plugins missing | `nvim --headless "+Lazy! sync" +qa` |
| tmux plugins missing | Inside tmux press `Ctrl-b` then `I` |
| Commit blocked by gitleaks | Remove the secret from the staged file and commit again. Never commit real secrets |
| `sudo` password prompt | Normal — needed for package installs, `/usr/local/bin` tools, and changing shell |
| Language server errors | Open `:Mason` and install the server, or run `:LazyHealth` |
