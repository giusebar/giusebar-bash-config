git clone https://github.com/magicmonty/bash-git-prompt.git ~/.bash-git-prompt --depth=1

sudo apt update && install terminator

mkdir -p ~/.config/terminator
cp ~/giusebar-bash-config/terminator_config ~/.config/terminator/config

if ! [ -e ~/.gitconfig ]; then
    ln -s  ~/giusebar-bash-config/.gitconfig ~/
fi

echo "source ~/giusebar-bash-config/source.bash" >> ~/.bashrc
