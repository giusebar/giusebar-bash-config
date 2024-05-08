# Expand the history size
export HISTFILESIZE=100000
export HISTSIZE=100000
export HISTIGNORE="(ls|cd|pwd|exit|cd)*"

# Don't put duplicate lines in the history and do not add lines that start with a space
export HISTCONTROL=erasedups:ignoredups:ignorespace

# Check the window size after each command and, if necessary, update the values of LINES and COLUMNS
shopt -s checkwinsize

# Causes bash to append to history instead of overwriting it so if you start a new terminal, you have old session history
shopt -s histappend
PROMPT_COMMAND='history -a'

# Allow ctrl-S for history navigation (with ctrl-R)
stty -ixon

bind '"\C-r": "\C-a hstr -- \C-j"'
