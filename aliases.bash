alias bd='cd $OLDPWD'
alias lh='ls -d .* --color=auto'
alias lt='ls --human-readable --size -1 -S --classify'
alias lgr='ls | grep'
alias gh='history|grep'
alias isinstalled='dpkg -l | grep'
alias paux='ps aux | grep'
alias diskusage='df -hl --total | grep total'

## useful IT commands
alias netcat="nc -vz -w 3" # IP and PORT
alias tr_port="mtr --tcp -n -r -c 5 -P" # PORT and IP
alias ports="sudo ss -ltn"
alias meminfo="free -m -l -t"

# bash
eval "$(navi widget bash)"

## docker commands
new_docker() {
    name_string=""
    if [ ! -z "$2" ] ; then
       name_string="--name $2"
    fi
    docker run $name_string -it --network=host -e DISPLAY -e QT_X11_NO_MITSHM=1 -e LOCAL_USER_ID=$(id -u) -v /tmp/.X11-unix:/tmp/.X11-unix:rw $1 bash
}

new_docker_privileged() {
    name_string=""
    if [ ! -z "$2" ] ; then
       name_string="--name $2"
    fi
    docker run $name_string -it --privileged --network=host -e DISPLAY -e QT_X11_NO_MITSHM=1 -e LOCAL_USER_ID=$(id -u) -v /tmp/.X11-unix:/tmp/.X11-unix:rw $1 bash
}

add_docker_key()
{
	docker exec $1 mkdir -p /home/user/.ssh/
    docker cp ~/.ssh/github_id_rsa $1:/home/user/.ssh/
    docker cp ~/.ssh/github_id_rsa.pub $1:/home/user/.ssh/
	sudo sed -i '$ a\IdentityFile ~/.ssh/github_id_rsa' /etc/ssh/ssh_config
}

add_docker_key_esm()
{
	docker exec $1 mkdir -p /home/user/.ssh/
    docker cp ~/.ssh/id_rsa $1:/home/user/.ssh/
    docker cp ~/.ssh/id_rsa.pub $1:/home/user/.ssh/
	sudo sed -i '$ a\IdentityFile ~/.ssh/id_rsa' /etc/ssh/ssh_config
}

## lxc user ssh
lxc_ubuntu_user()
{
	lxc exec "$1" -- sudo --login --user ubuntu
}

## multipass ssh key for X forwarding
multipass_setx()
{
	multipass exec $1 -- bash -c "echo `cat ~/.ssh/id_rsa.pub` >> ~/.ssh/authorized_keys"
}

## clean up multipass snapcraft leftover
multipass_snapcraft_clean() {
    instances=$(multipass list --format csv | tail -n +2 | cut -d ',' -f 1)

    while IFS= read -r instance; do
        if [[ "$instance" == "snapcraft-"* ]]; then
            echo "Deleting $instance..."
            multipass delete --purge "$instance"
        fi
    done <<< "$instances"
}

## work prodstack access
alias ps5="ssh giusebar@robotics-bastion-ps5"
alias ps6="ssh giusebar@robotics-bastion-ps6"

## snap aliases
alias snapsh="sudo snap run --shell"
snap_commands() {
    local snap_info=$(snap info "$1")
    local commands_start=$(echo "$snap_info" | grep -n "commands:" | cut -d: -f1)
    local commands_end=$(echo "$snap_info" | grep -E -n "refresh-date:|services:|snap-id:" | cut -d: -f1 | head -n 1)
    local commands_content=$(echo "$snap_info" | sed -n "$((commands_start+1)),$((commands_end-1))p" | sed '/^$/d')

    echo "$commands_content"
}

function snap_common() { 
	cd "/var/snap/$1/common" 
}

alias snapcraft_experimental="SNAPCRAFT_ENABLE_EXPERIMENTAL_EXTENSIONS=1 snapcraft"
alias snapcraft_here_experimental="SNAPCRAFT_ENABLE_EXPERIMENTAL_EXTENSIONS=1 snapcraft_here"

# Extracts any archive(s) (if unp isn't installed)
extract () {
	for archive in $*; do
		if [ -f $archive ] ; then
			case $archive in
				*.tar.bz2)   tar xvjf $archive    ;;
				*.tar.gz)    tar xvzf $archive    ;;
				*.bz2)       bunzip2 $archive     ;;
				*.rar)       rar x $archive       ;;
				*.gz)        gunzip $archive      ;;
				*.tar)       tar xvf $archive     ;;
				*.tbz2)      tar xvjf $archive    ;;
				*.tgz)       tar xvzf $archive    ;;
				*.zip)       unzip $archive       ;;
				*.Z)         uncompress $archive  ;;
				*.7z)        7z x $archive        ;;
				*)           echo "don't know how to extract '$archive'..." ;;
			esac
		else
			echo "'$archive' is not a valid file!"
		fi
	done
}

# copy with progress bar
cpp()
{
	set -e
	strace -q -ewrite cp -- "${1}" "${2}" 2>&1 \
	| awk '{
	count += $NF
	if (count % 10 == 0) {
		percent = count / total_size * 100
		printf "%3d%% [", percent
		for (i=0;i<=percent;i++)
			printf "="
			printf ">"
			for (i=percent;i<100;i++)
				printf " "
				printf "]\r"
			}
		}
	END { print "" }' total_size=$(stat -c '%s' "${1}") count=0
}
