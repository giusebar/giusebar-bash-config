source "$HOME/giusebar-bash-config/aliases.bash"
source "$HOME/giusebar-bash-config/snapcraft_here.bash"
source "$HOME/giusebar-bash-config/snap_install.bash"
source "$HOME/giusebar-bash-config/history.bash"

## pretty git prompt
if [ -f "$HOME/.bash-git-prompt/gitprompt.sh" ]; then
    GIT_PROMPT_ONLY_IN_REPO=1
    GIT_PROMPT_THEME=Solarized
    source "$HOME/.bash-git-prompt/gitprompt.sh"
fi
