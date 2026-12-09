#!/bin/bash

log() { echo -e "\033[1;32m[+] $*\033[0m"; }

# check dependencies
log "Checking dependencies..."
for dep in curl git sudo tar grep; do
  if ! command -v "$dep" >/dev/null; then
    echo "Installing missing dependency: $dep"
    sudo apt install -y "$dep"
  fi
done

# install apt packages
log "Installing apt packages..."
sudo add-apt-repository ppa:ultradvorka/ppa && sudo apt update
sudo apt install -y silversearcher-ag duf terminator hstr

# setup bash-git-prompt
log "Setting up bash-git-prompt..."
if [ ! -d "$HOME/.bash-git-prompt" ]; then
  git clone https://github.com/magicmonty/bash-git-prompt.git ~/.bash-git-prompt --depth=1
else
  echo "bash-git-prompt already installed."
fi

# install lazygit
install_lazygit() {
  if ! command -v lazygit &>/dev/null; then
    log "Installing lazygit..."
    LAZYGIT_VERSION=$(curl -s "https://api.github.com/repos/jesseduffield/lazygit/releases/latest" |
                      grep -Po '"tag_name": *"v\K[^"]*')
    curl -Lo /tmp/lazygit.tar.gz "https://github.com/jesseduffield/lazygit/releases/download/v${LAZYGIT_VERSION}/lazygit_${LAZYGIT_VERSION}_Linux_x86_64.tar.gz"
    tar xf /tmp/lazygit.tar.gz -C /tmp lazygit
    sudo install /tmp/lazygit -D -t /usr/local/bin/
  else
    log "lazygit already installed."
  fi
}
install_lazygit

## install fzf
log "Setting up fzf..."
if [ ! -d ~/.fzf ]; then
  log "Installing fzf..."
  git clone --depth 1 https://github.com/junegunn/fzf.git ~/.fzf
  ~/.fzf/install --key-bindings --completion --no-update-rc
fi

log "Setting up terminator configuration..."
# setup terminator
mkdir -p ~/.config/terminator
cp ~/giusebar-bash-config/terminator.config ~/.config/terminator/config

# setup gitconfig
log "Setting up git configuration..."
if [ ! -f ~/.gitconfig ]; then
  ln -s ~/giusebar-bash-config/.gitconfig ~/
else
  log "~/.gitconfig already exists, skipping."
fi

# Install bin scripts
log "Installing bin scripts..."
bash install_bin.bash

# Install Obsidian and vault
log "Installing Obsidian and vault..."
bash install_obsidian.sh

# source stuff
log "Configuring ~/.bashrc to source giusebar-bash-config..."
if ! grep -Fxq "source ~/giusebar-bash-config/source.bash" ~/.bashrc; then
  echo "source ~/giusebar-bash-config/source.bash" >> ~/.bashrc
  log "Added source line to ~/.bashrc"
fi

# setup opencode config
log "Setting up opencode config..."
OPENCODE_SRC="$(cd "$(dirname "$0")" && pwd)/opencode"
mkdir -p "$HOME/.config/opencode"
ln -sfn "$OPENCODE_SRC/skills" "$HOME/.config/opencode/skills"
ln -sfn "$OPENCODE_SRC/agents" "$HOME/.config/opencode/agents"
ln -sfn "$OPENCODE_SRC/commands" "$HOME/.config/opencode/commands"
ln -sf "$OPENCODE_SRC/AGENTS.md" "$HOME/.config/opencode/AGENTS.md"
ln -sf "$OPENCODE_SRC/opencode.jsonc" "$HOME/.config/opencode/opencode.jsonc"

log "Computer has been successfully giusebarified. ✅"
