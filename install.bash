# ## setup bash-git-prompt
git clone https://github.com/magicmonty/bash-git-prompt.git ~/.bash-git-prompt --depth=1

## setup lazygit
LAZYGIT_VERSION=$(curl -s "https://api.github.com/repos/jesseduffield/lazygit/releases/latest" | \grep -Po '"tag_name": *"v\K[^"]*')
curl -Lo lazygit.tar.gz "https://github.com/jesseduffield/lazygit/releases/download/v${LAZYGIT_VERSION}/lazygit_${LAZYGIT_VERSION}_Linux_x86_64.tar.gz"
tar xf lazygit.tar.gz lazygit
sudo install lazygit -D -t /usr/local/bin/

## setup silversearcher
sudo apt install silversearcher-ag

## install duf
sudo apt install duf

## setup hstr
sudo add-apt-repository ppa:ultradvorka/ppa && sudo apt update
sudo apt install hstr

## install fzf
git clone --depth 1 https://github.com/junegunn/fzf.git ~/.fzf && ~/.fzf/install

## install navi
$ bash <(curl -sL https://raw.githubusercontent.com/denisidoro/navi/master/scripts/install)

# setup terminator
sudo apt update && sudo apt install terminator
mkdir -p ~/.config/terminator
cp ~/giusebar-bash-config/terminator.config ~/.config/terminator/
mv ~/.config/terminator/terminator.config ~/.config/terminator/config

# setup gitconfig
if ! [ -e ~/.gitconfig ]; then
    ln -s  ~/giusebar-bash-config/.gitconfig ~/
fi

# Install bin scripts
bash install_bin.bash

# Install Obsidian and vault
bash install_obsidian.sh

# source stuff
echo "source ~/giusebar-bash-config/source.bash" >> ~/.bashrc
