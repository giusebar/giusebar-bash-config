alias bd="cd $OLDPWD"
alias lh='ls -d .* --color=auto'
alias lt='ls --human-readable --size -1 -S --classify'
alias lgr='ls | grep'
alias gh='history|grep'
alias isinstalled='dpkg -l | grep'

## useful IT commands
alias netcat="nc -vz -w 3" # IP and PORT
alias tr_port="mtr --tcp -n -r -c 5 -P" # PORT and IP
alias ports="sudo ss -ltn"

## docker commands
new_docker() {
    name_string=""
    if [ ! -z "$2" ] ; then
       name_string="--name $2"
    fi
    docker run $name_string -it --network=host -e DISPLAY -e QT_X11_NO_MITSHM=1 -e LOCAL_USER_ID=$(id -u) -v /tmp/.X11-unix:/tmp/.X11-unix:rw $1 bash
}

## easily add my ssh keys to a docker
add_docker_key()
{
    docker cp ~/.ssh/id_rsa $1:/home/user/.ssh
    docker cp ~/.ssh/id_rsa.pub $1:/home/user/.ssh

    docker exec $1 sh -c 'echo hello >>  /home/user/.ssh/authorized_keys'

    docker exec $1 echo eval "$(ssh-agent -s)"
    docker exec $1 sleep 1
    docker exec $1 ssh-add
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
