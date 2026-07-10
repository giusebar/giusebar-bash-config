alias bd="cd $OLDPWD"
alias lh='ls -d .* --color=auto'
alias lt='ls --human-readable --size -1 -S --classify'
alias lgr='ls | grep'
alias gh='history|grep'
alias isinstalled='dpkg -l | grep'
alias paux='ps aux | grep'
alias diskusage='df -hl --total | grep total'
alias f="find . | grep "

# alias chmod commands
alias mx='chmod a+x'
alias 000='chmod -R 000'
alias 644='chmod -R 644'
alias 666='chmod -R 666'
alias 755='chmod -R 755'
alias 777='chmod -R 777'

# Alias's for archives
alias mktar='tar -cvf'
alias mkbz2='tar -cvjf'
alias mkgz='tar -cvzf'
alias untar='tar -xvf'
alias unbz2='tar -xvjf'
alias ungz='tar -xvzf'

## useful IT commands
alias netcat="nc -vz -w 3" # IP and PORT
alias tr_port="mtr --tcp -n -r -c 5 -P" # PORT and IP
alias ports="sudo ss -ltn"
alias meminfo="free -m -l -t"

# bash
#eval "$(navi widget bash)"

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

dockersh() {
    docker exec -it $1 bash
}

add_docker_key()
{
	docker exec $1 mkdir -p /home/user/.ssh/
    docker cp ~/.ssh/github_id_rsa $1:/home/user/.ssh/
    docker cp ~/.ssh/github_id_rsa.pub $1:/home/user/.ssh/
	sudo sed -i '$ a\IdentityFile ~/.ssh/github_id_rsa' /etc/ssh/ssh_config
}

## lxc user ssh
lxc_ubuntu_user() {
  local container="$1"
  local project="${2:-default}"
  lxc exec "$container" --project "$project" -- sudo --login --user ubuntu
}

## multipass ssh key for X forwarding
multipass_add_git_key()
{
    local instance="$1"
    local git_host="${2:-github.com}"
    local remote_user="${3:-ubuntu}"
    local ssh_dir="/home/${remote_user}/.ssh"
    local identity_file=""
    local public_key=""
    local remote_key_name=""

    if [[ -z "$instance" ]]; then
        echo "Usage: multipass_add_git_key <instance> [git-host] [remote-user]"
        return 1
    fi

    while read -r _ candidate; do
        candidate="${candidate/#\~/$HOME}"
        if [[ "$candidate" != "none" && -f "$candidate" ]]; then
            identity_file="$candidate"
            break
        fi
    done < <(ssh -G "$git_host" 2>/dev/null | awk '/^identityfile / { print $1, $2 }')

    if [[ -z "$identity_file" ]]; then
        echo "Could not resolve a local SSH identity for ${git_host}. Configure one in ~/.ssh/config or with your default SSH keys."
        return 1
    fi

    public_key="${identity_file}.pub"
    if [[ ! -f "$public_key" ]]; then
        echo "Missing public key ${public_key}"
        return 1
    fi

    remote_key_name="$(basename "$identity_file")"

    multipass exec "$instance" -- mkdir -p "$ssh_dir"
    multipass transfer "$identity_file" "$instance:${ssh_dir}/${remote_key_name}"
    multipass transfer "$public_key" "$instance:${ssh_dir}/${remote_key_name}.pub"
    multipass exec "$instance" -- bash -c "chmod 700 ~/.ssh && chmod 600 ~/.ssh/${remote_key_name} && chmod 644 ~/.ssh/${remote_key_name}.pub && grep -qxF 'Host ${git_host}' ~/.ssh/config 2>/dev/null || printf 'Host ${git_host}\n    IdentityFile ~/.ssh/${remote_key_name}\n' >> ~/.ssh/config && chmod 600 ~/.ssh/config"
}

multipass_setx()
{
	multipass exec $1 -- bash -c "echo `cat ~/.ssh/id_ed25519.pub` >> ~/.ssh/authorized_keys"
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

mcp() {
    local file="$1"
    local dest="${2:-/home/ubuntu/}"
    local instance="$3"

    if [[ -z "$file" ]]; then
        echo "❌ Usage: mcp <local-file> [remote-path] [instance]"
        return 1
    fi

    if [[ ! -e "$file" ]]; then
        echo "❌ Error: File '$file' does not exist."
        return 1
    fi

    # Prompt for instance if not provided
    if [[ -z "$instance" ]]; then
        echo "🖥  Available Multipass instances:"
        multipass list | awk 'NR==1 || /Running/ { print $1 }'
        read -rp "👉 Enter instance name: " instance
    fi

    # Ensure trailing slash
    dest="${dest%/}/"

    echo "📤 Transferring '$file' → ${instance}:${dest}"
    if [[ -d "$file" ]]; then
        multipass transfer --recursive "$file" "${instance}:${dest}"
    else
        multipass transfer "$file" "${instance}:${dest}"
    fi
}

## work prodstack access
alias ps5="ssh giusebar@robotics-bastion-ps5"
alias ps6="ssh giusebar@robotics-bastion-ps6"
alias ps7="ssh robotics-bastion-ps7.canonical.is -l giusebar"
alias gitlab-ps7="sshuttle -r giusebar@robotics-bastion-ps7.canonical.is 10.151.177.124"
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

# Copy and go to the directory
cpg ()
{
	if [ -d "$2" ];then
		cp $1 $2 && cd $2
	else
		cp $1 $2
	fi
}

# Move and go to the directory
mvg ()
{
	if [ -d "$2" ];then
		mv $1 $2 && cd $2
	else
		mv $1 $2
	fi
}

# Create and go to the directory
mkdirg ()
{
	mkdir -p $1
	cd $1
}

