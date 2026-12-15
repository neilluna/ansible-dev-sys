#!/usr/bin/env bash

readonly SCRIPT_VERSION=1.0.0

readonly SCRIPT_NAME=$(basename ${BASH_SOURCE[0]})
readonly SCRIPT_DIR=$(dirname ${BASH_SOURCE[0]})
readonly SCRIPT_PATH=${BASH_SOURCE[0]}

function echo_usage()
{
	echo "${SCRIPT_NAME} - Version ${SCRIPT_VERSION}"
	echo ""
	echo "Provision a development system."
	echo ""
	echo "Usage: ${SCRIPT_NAME} [options] [<tag> ...]"
	echo ""
	echo "Args:"
	echo "  <tag> ...      Ansible playbook tags to apply during provisioning."
	echo ""
	echo "Options:"
	echo "      --help     Output this help information."
	echo "  -v, --version  Output the version."
}

# ANSI color escape sequences for use in echo_color().
readonly BLACK='\e[30m'
readonly RED='\e[31m'
readonly GREEN='\e[32m'
readonly YELLOW='\e[33m'
readonly BLUE='\e[34m'
readonly MAGENTA='\e[35m'
readonly CYAN='\e[36m'
readonly WHITE='\e[37m'
readonly RESET='\e[0m'

# Echo a color message.
# Echoing ANSI escape codes for color works, yet tput does not.
# This may be caused by tput not being able to determine the terminal type.
# Usage: echo_color color message
function echo_color()
{
	local color=${1}
	local message=${2}
	echo -e "${color}${message}${RESET}"
}

# Echo an informational message.
# Usage: echo_info message
function echo_info()
{
	local message=${1}
	echo_color ${CYAN} "${message}"
}

# Echo a warning message.
# Usage: echo_warning message
function echo_warning()
{
	local message=${1}
	echo_color ${YELLOW} "${message}"
}

# Echo an error message.
# Usage: echo_error message
function echo_error()
{
	local message=${1}
	echo_color ${RED} "${SCRIPT_NAME}: Error: ${message}"
}

# Echo an error message and exit.
# Usage: echo_error_and_exit message
function echo_error_and_exit()
{
	local message=${1}
	echo_error "${message}"
	exit 1
}

# Set the mode of a file or directory.
# Specify whether to use sudo when setting the mode.
# Valid values for use_sudo are "use_sudo", or any other value to indicate no sudo.
# Usage: set_mode use_sudo mode file_or_dir
function set_mode()
{
	local use_sudo=${1}
	local mode=${2}
	local file_or_dir=${3}
	echo_info "Setting mode for ${file_or_dir} to ${mode} ..."
	if [ "${use_sudo}" = "use_sudo" ]; then
		sudo chmod ${mode} ${file_or_dir}
	else
		chmod ${mode} ${file_or_dir}
	fi
}

# Create a directory, if it does not exist.
# If created, then set the mode of the new directory.
# Usage: create_dir_with_mode mode dir
function create_dir_with_mode()
{
	local mode=${1}
	local dir=${2}
	[ -d ${dir} ] && return
	echo_info "Creating ${dir} ..."
	mkdir -p ${dir}
	set_mode dont_use_sudo ${mode} ${dir}
}

# Check if a program exists and is executable by this user.
# Echo an error message and exit the script if the program does not exist or is not executable by this user.
# Usage: check_program program
function check_program()
{
	local program=${1}
	echo_info "Checking for program '${program}' ..."
	local full_path=$(which ${program})
	if [ -z "${full_path}" ]; then
		echo_error_and_exit "Cannot find '${program}'."
	fi
	echo_info "Found program '${program}' at '${full_path}'."
	if [ ! -x "${full_path}" ]; then
		echo_error_and_exit "'${full_path}' is not executable."
	fi
}

# Attempt a command up to four times; one initial attempt followed by three reties.
# Attempts are spaced 15 seconds apart.
# Echo an error message and exit the script if the command fails after all retries.
# Usage: retry_if_fail command args
function retry_if_fail()
{
	echo_info "Attempting command: '${*}'"
	${*}
	if [ ${?} -ne 0 ]; then
		local max_retries=3
		local retry=1
		local retry_wait=15
		while [ ${retry} -le ${max_retries} ]; do
			echo_warning "'${*}' failed. Will retry in ${retry_wait} seconds."
			sleep ${retry_wait}
			echo_info "Retrying '${*}' (${retry} of ${max_retries}) ..."
			${*} && break
			retry=$[$retry + 1]
		done
		if [ ${retry} -gt ${max_retries} ]; then
			echo_error_and_exit "'${*}' failed after $[$max_retries + 1] attempts."
		fi
	else
		echo_info "'${*}' succeeded."
	fi
}

# Modes for provisioned directory and file assets.
# This will keep things private.
# Along with other things, these modes are also used for private keys and credentials.
readonly ASSET_DIR_MODE=u+rwx,go-rwx
readonly ASSET_FILE_MODE=u+rw-x,go-rwx
readonly ASSET_SCRIPT_MODE=u+rwx,go-rwx

# Argument variables with default values.
ansible_tags=

# Parse the options using GNU getopt.
# On Mac OS X and FreeBSD, you have to install GNU getopt separately.
readonly GETOPT_SHORT_OPTIONS="v"
readonly GETOPT_LONG_OPTIONS="help,version"
parsed_args=$(getopt -o ${GETOPT_SHORT_OPTIONS} -l ${GETOPT_LONG_OPTIONS} -n ${SCRIPT_NAME} -- "${@}")
return_code=${?}
readonly PARSED_ARGS=${parsed_args}
if [ ${return_code} -ne 0 ]; then
	echo_error_and_exit "getopt returned ${return_code}" >&2
fi

# Re-index positional arguments to match parsed structure.
# The quotes around "${PARSED_ARGS}" are necessary.
eval set -- "${PARSED_ARGS}"

# Parse the command line arguments.
while true; do
	case "${1}" in
		--help)
			echo_usage
			exit 0
			;;
		-v | --version)
			echo "${SCRIPT_VERSION}"
			exit 0
			;;
		--)
			shift
			break
			;;
	esac
done
while [ ${#} -gt 0 ]; do
	if [ -z "${ansible_tags}" ]; then
		ansible_tags="${1}"
	else
		ansible_tags="${ansible_tags},${1}"
	fi
	shift
done

echo_info "Script: ${SCRIPT_PATH}"
echo_info "Current user: $(whoami)"
echo_info "Home directory: ${HOME}"
echo_info "Current directory: $(pwd)"

[ ! -z "${DEV_SYS_CALLED_FROM_SELF_UPDATE}" ] && echo_info "Called from self update ..."

# Make installations non-interactive.
readonly DEBIAN_FRONTEND_VAR="DEBIAN_FRONTEND=noninteractive"
export ${DEBIAN_FRONTEND_VAR}
readonly APT_GET_OPTIONS="--yes --option Dpkg::Options::=--force-confdef --option Dpkg::Options::=--force-confold"

# Do not buffer Python stdout.
export PYTHONUNBUFFERED=TRUE

# Create the dev-sys assets directory.
readonly ASSETS_DIR=${HOME}/.dev-sys
create_dir_with_mode ${ASSET_DIR_MODE} ${ASSETS_DIR}

# Determine the Ansible tags to use.
saved_ansible_tags=always
readonly DEV_SYS_VARS_SCRIPT=${ASSETS_DIR}/dev-sys-vars.sh
[ -f ${DEV_SYS_VARS_SCRIPT} ] && source ${DEV_SYS_VARS_SCRIPT}
[ -z "${ansible_tags}" ] && ansible_tags=${saved_ansible_tags}
echo_info "Ansible tags: ${ansible_tags}"

# Save the Ansible tags.
echo_info "Creating ${DEV_SYS_VARS_SCRIPT} ..."
cat << EOF >| ${DEV_SYS_VARS_SCRIPT}
#!/usr/bin/env bash
saved_ansible_tags=${ansible_tags}
EOF
set_mode dont_use_sudo ${ASSET_SCRIPT_MODE} ${DEV_SYS_VARS_SCRIPT}

echo_info "Checking dependencies ..."
check_program ssh
check_program ssh-keygen
check_program ssh-keyscan

# Create the SSH directory.
readonly SSH_DIR=${HOME}/.ssh
create_dir_with_mode u+rwx,go-rwx ${SSH_DIR}

# Create the SSH keys used to run commands as the dev-sys user.
readonly SSH_KEY_BASENAME=id_dev-sys
readonly SSH_PRIVATE_KEY_FILE=${ASSETS_DIR}/${SSH_KEY_BASENAME}
readonly SSH_PUBLIC_KEY_FILE=${ASSETS_DIR}/${SSH_KEY_BASENAME}.pub
if [ ! -f ${SSH_PRIVATE_KEY_FILE} ]; then
	echo_info "Creating new SSH keys for use by dev-sys ..."
	ssh-keygen -C ${SSH_KEY_BASENAME} -f ${SSH_PRIVATE_KEY_FILE} -N ""
	set_mode dont_use_sudo u+rw-x,go-rwx ${SSH_PRIVATE_KEY_FILE}
	set_mode dont_use_sudo u+rw-x,go-rwx ${SSH_PUBLIC_KEY_FILE}
fi
readonly SSH_PUBLIC_KEY_CONTENTS=$(cat ${SSH_PUBLIC_KEY_FILE})
readonly SSH_AUTHORIZED_KEYS_FILE=${SSH_DIR}/authorized_keys
if [ ! -f ${SSH_AUTHORIZED_KEYS_FILE} ]; then
	echo_info "Creating ${SSH_AUTHORIZED_KEYS_FILE} ..."
	touch ${SSH_AUTHORIZED_KEYS_FILE}
	set_mode dont_use_sudo u+rw-x,go-rwx ${SSH_AUTHORIZED_KEYS_FILE}
fi
grep -Fx "${SSH_PUBLIC_KEY_CONTENTS}" ${SSH_AUTHORIZED_KEYS_FILE} >/dev/null
if [ ${?} -ne 0 ]; then
	echo_info "Adding the dev-sys SSH public key to ${SSH_AUTHORIZED_KEYS_FILE} ..."
	echo "${SSH_PUBLIC_KEY_CONTENTS}" >> ${SSH_AUTHORIZED_KEYS_FILE}
fi

# Adds 127.0.0.1 to this user's known_hosts file.
# This allows Ansible to SSH to 127.0.0.1 without being prompted to confirm the host's authenticity.
readonly SSH_KNOWN_HOSTS_FILE=${HOME}/.ssh/known_hosts
if [ ! -f ${SSH_KNOWN_HOSTS_FILE} ]; then
	echo_info "Creating ${SSH_KNOWN_HOSTS_FILE} ..."
	touch ${SSH_KNOWN_HOSTS_FILE}
	set_mode dont_use_sudo u+rw-x,go-rwx ${SSH_KNOWN_HOSTS_FILE}
fi
ssh-keygen -F 127.0.0.1 -f ${SSH_KNOWN_HOSTS_FILE} >/dev/null 2>&1
if [ ${?} -ne 0 ]; then
	echo_info "Adding 127.0.0.1 to ${SSH_KNOWN_HOSTS_FILE} ..."
	ssh-keyscan -H 127.0.0.1 >> ${SSH_KNOWN_HOSTS_FILE} 2>/dev/null
	ssh-keygen -F 127.0.0.1 -f ${SSH_KNOWN_HOSTS_FILE} >/dev/null 2>&1
	if [ ${?} -ne 0 ]; then
		echo_error_and_exit "Failed to add 127.0.0.1 to ${SSH_KNOWN_HOSTS_FILE}"
	fi
fi

echo_info "Checking SSH connectivity to the local host ..."
ssh $(whoami)@127.0.0.1 -i ${SSH_PRIVATE_KEY_FILE} echo Success || exit 1

readonly INSTALLATION_MANIFEST_FILE=${ASSETS_DIR}/installation-manifest.txt

if [ ! -f ${INSTALLATION_MANIFEST_FILE} ]; then
	echo_info "Creating ${INSTALLATION_MANIFEST_FILE} ..."
	touch ${INSTALLATION_MANIFEST_FILE}
	set_mode dont_use_sudo ${ASSET_FILE_MODE} ${INSTALLATION_MANIFEST_FILE}
fi

echo_info "Running apt-get update ..."
retry_if_fail sudo ${DEBIAN_FRONTEND_VAR} apt-get update ${APT_GET_OPTIONS}

echo_info "Running apt-get upgrade ..."
retry_if_fail sudo ${DEBIAN_FRONTEND_VAR} apt-get upgrade ${APT_GET_OPTIONS}

echo_info "Installing or updating software-properties-common ..."
retry_if_fail sudo ${DEBIAN_FRONTEND_VAR} apt-get install software-properties-common ${APT_GET_OPTIONS}

which git >/dev/null 2>&1
if [ ${?} -ne 0 ]; then
	echo_info "Installing git ..."
	retry_if_fail sudo ${DEBIAN_FRONTEND_VAR} apt-get install git ${APT_GET_OPTIONS}

	echo_info "Adding git to ${INSTALLATION_MANIFEST_FILE} ..."
	echo git >> ${INSTALLATION_MANIFEST_FILE}
fi

# ansible-dev-sys: Where is it, and is it being managed by an external process?
# If ansible-dev-sys is being managed by an external process, then this script will not update it.
readonly ANSIBLE_DEV_SYS_VARS_SCRIPT=${ASSETS_DIR}/ansible-dev-sys-vars.sh
if [ -f ${ANSIBLE_DEV_SYS_VARS_SCRIPT} ]; then
	echo_info "Sourcing ${ANSIBLE_DEV_SYS_VARS_SCRIPT} ..."
	source ${ANSIBLE_DEV_SYS_VARS_SCRIPT}
else
	readonly ANSIBLE_DEV_SYS_DIR=${ASSETS_DIR}/ansible-dev-sys
	readonly ANSIBLE_DEV_SYS_MANAGED_EXTERNALLY=false
fi

# If ansible-dev-sys is being managed by this script (not externally), then install or update it.
if [ ${ANSIBLE_DEV_SYS_MANAGED_EXTERNALLY} == false ]; then
	readonly ANSIBLE_DEV_SYS_UPDATE_SCRIPT=${ASSETS_DIR}/ansible-dev-sys-update.sh
	if [ -z "${DEV_SYS_CALLED_FROM_SELF_UPDATE}" ]; then

		# Clone a new copy of ansible-dev-sys.
		readonly NEW_ANSIBLE_DEV_SYS_DIR=${ASSETS_DIR}/new-ansible-dev-sys
		readonly ANSIBLE_DEV_SYS_URL=https://github.com/neilluna/ansible-dev-sys.git
		echo_info "Cloning ${ANSIBLE_DEV_SYS_URL} to ${NEW_ANSIBLE_DEV_SYS_DIR} ..."
		retry_if_fail git clone ${ANSIBLE_DEV_SYS_URL} ${NEW_ANSIBLE_DEV_SYS_DIR}
		if [ ! -z "${ANSIBLE_DEV_SYS_VERSION}" ]; then
			pushd ${NEW_ANSIBLE_DEV_SYS_DIR} >/dev/null
			echo_info "Switching to branch ${ANSIBLE_DEV_SYS_VERSION} ..."
			git checkout ${ANSIBLE_DEV_SYS_VERSION} || exit 1
			popd >/dev/null
		fi
		git config core.filemode false
		readonly NEW_DEV_SYS_SCRIPT=${NEW_ANSIBLE_DEV_SYS_DIR}/dev-sys.sh
		set_mode dont_use_sudo ${ASSET_SCRIPT_MODE} ${NEW_DEV_SYS_SCRIPT}

		# Create a separate update script.
		echo_info "Creating ${ANSIBLE_DEV_SYS_UPDATE_SCRIPT} ..."
		cat <<-EOF >| ${ANSIBLE_DEV_SYS_UPDATE_SCRIPT}
		#!/usr/bin/env bash
		cd ${HOME}
		EOF
		if [ -d ${ANSIBLE_DEV_SYS_DIR} ]; then
			cat <<-EOF >> ${ANSIBLE_DEV_SYS_UPDATE_SCRIPT}
			echo -e "${CYAN}Removing ${ANSIBLE_DEV_SYS_DIR} ...${RESET}"
			rm -rf ${ANSIBLE_DEV_SYS_DIR} || exit 1
			EOF
		fi
		cat <<-EOF >> ${ANSIBLE_DEV_SYS_UPDATE_SCRIPT}
		echo -e "${CYAN}Moving ${NEW_ANSIBLE_DEV_SYS_DIR} to ${ANSIBLE_DEV_SYS_DIR} ...${RESET}"
		mv ${NEW_ANSIBLE_DEV_SYS_DIR} ${ANSIBLE_DEV_SYS_DIR} || exit 1
		readonly DEV_SYS_SCRIPT=${ANSIBLE_DEV_SYS_DIR}/dev-sys.sh
		echo -e "${CYAN}Executing ${DEV_SYS_SCRIPT} ...${RESET}"
		EOF
		cat <<-'EOF' >> ${ANSIBLE_DEV_SYS_UPDATE_SCRIPT}
		DEV_SYS_CALLED_FROM_SELF_UPDATE=not_blank exec $(which bash) -c "${DEV_SYS_SCRIPT}"
		EOF
		set_mode dont_use_sudo ${ASSET_SCRIPT_MODE} ${ANSIBLE_DEV_SYS_UPDATE_SCRIPT}
		echo_info "Executing ${ANSIBLE_DEV_SYS_UPDATE_SCRIPT} ..."
		exec $(which bash) -c "${ANSIBLE_DEV_SYS_UPDATE_SCRIPT}"
	else
		echo_info "Removing ${ANSIBLE_DEV_SYS_UPDATE_SCRIPT} ..."
		rm -f ${ANSIBLE_DEV_SYS_UPDATE_SCRIPT}
	fi
fi

# Create a proxy to this script.
readonly DEV_SYS_PROXY_SCRIPT=${ASSETS_DIR}/dev-sys-proxy.sh
echo_info "Creating ${DEV_SYS_PROXY_SCRIPT} ..."
cat << EOF >| ${DEV_SYS_PROXY_SCRIPT}
#!/usr/bin/env bash
readonly DEV_SYS_SCRIPT=${SCRIPT_PATH}
EOF
cat << 'EOF' >> ${DEV_SYS_PROXY_SCRIPT}
exec $(which bash) -c "${DEV_SYS_SCRIPT} ${*}"
EOF
chmod ${ASSET_SCRIPT_MODE} ${DEV_SYS_PROXY_SCRIPT}

# bash-environment: Where is it, and is it being managed by an external process?
# If bash-environment is being managed externally, then the Ansible bash-environment role will not update it.
readonly BASH_ENVIRONMENT_VARS_SCRIPT=${ASSETS_DIR}/bash-environment-vars.sh
if [ -f ${BASH_ENVIRONMENT_VARS_SCRIPT} ]; then
	echo_info "Sourcing ${BASH_ENVIRONMENT_VARS_SCRIPT} ..."
	source ${BASH_ENVIRONMENT_VARS_SCRIPT}
else
	readonly BASH_ENVIRONMENT_DIR=${ASSETS_DIR}/bash-environment
	readonly BASH_ENVIRONMENT_MANAGED_EXTERNALLY=false
fi

# Install or update the pyenv dependencies.
# https://github.com/pyenv/pyenv/wiki#suggested-build-environment
echo_info "Installing or updating the pyenv prerequisites ..."
retry_if_fail sudo apt install --yes build-essential libssl-dev zlib1g-dev \
libbz2-dev libreadline-dev libsqlite3-dev curl \
libncursesw5-dev xz-utils tk-dev libxml2-dev libxmlsec1-dev libffi-dev liblzma-dev \
llvm

# Install or update pyenv.
# Using pyenv will reduce the risk of corrupting the system Python.
pyenv_assets_dir=${ASSETS_DIR}/pyenv
create_dir_with_mode ${ASSET_DIR_MODE} ${pyenv_assets_dir}
if [ -z "${PYENV_ROOT}" ]; then
	export PYENV_ROOT=${HOME}/.pyenv
	export PATH=${PYENV_ROOT}/bin:${PATH}

	pyenv_installer_script=${pyenv_assets_dir}/pyenv-installer.sh
	echo_info "Downloading ${pyenv_installer_script} ..."
	retry_if_fail curl --silent --show-error https://pyenv.run --output ${pyenv_installer_script}
	chmod ${ASSET_SCRIPT_MODE} ${pyenv_installer_script}

	# Unfortunately, the pyenv installation script may not return an error code if something goes wrong.
	# This means that prefixing it with 'retry_if_fail' does no good.
	# The best that we can do is to run pyenv doctor after the installation.
	echo_info "Installing pyenv ..."
	${pyenv_installer_script}

	echo_info "Adding pyenv to ${installation_manifest_file} ..."
	echo pyenv >> ${installation_manifest_file}
else
	grep -xq pyenv ${installation_manifest_file} >/dev/null 2>&1
	if [ ${?} -eq 0 ]; then
		echo_info "Updating pyenv ..."
		retry_if_fail pyenv update
	fi
fi

# Create or update the pyenv script for bash-environment.
pyenv_vars_script=${pyenv_assets_dir}/pyenv-vars.sh
echo_info "Creating ${pyenv_vars_script} ..."
cat << EOF >| ${pyenv_vars_script}
#!/usr/bin/env bash
export PYENV_ROOT="${PYENV_ROOT}"
EOF
cat << 'EOF' >> ${pyenv_vars_script}
PATH="${PYENV_ROOT}/bin:${PATH}"
eval "$(pyenv init --path)"
eval "$(pyenv virtualenv-init -)"
EOF
chmod ${ASSET_SCRIPT_MODE} ${pyenv_vars_script}

echo_info "Sourcing ${pyenv_vars_script} ..."
source ${pyenv_vars_script}

echo_info "Checking pyenv ..."
pyenv doctor --cpython || exit 1

# Install an isolated instance of Python for use by the dev-sys tools and Ansible.
python_version=3.12.1
if [ ! -d ${PYENV_ROOT}/versions/${python_version} ]; then
	echo_info "Installing Python ${python_version} for the dev-sys Python virtual environment ..."
	retry_if_fail pyenv install ${python_version}
	pyenv rehash

	echo_info "Adding python-${python_version} to ${installation_manifest_file} ..."
	echo python-${python_version} >> ${installation_manifest_file}
fi

# Create or replace the dev-sys Python virtual environment.
if [ ! -d ${PYENV_ROOT}/versions/${python_version}/envs/dev-sys ]; then
	if [ ! -z "$(pyenv virtualenvs | awk '/^\*? +/ && ($1 == "*" ? $2 : $1) == "dev-sys"')" ]; then
		echo_info "Removing the old dev-sys Python virtual environment ..."
		pyenv virtualenv-delete --force dev-sys
	fi
	echo_info "Creating the dev-sys Python virtual environment ..."
	pyenv virtualenv ${python_version} dev-sys
fi
echo_info "Activating the dev-sys Python virtual environment ..."
export PYENV_VERSION=dev-sys

# Ansible prerequisite cryptography requires rust and cargo.
rust_assets_dir=${ASSETS_DIR}/rust
create_dir_with_mode ${ASSET_DIR_MODE} ${rust_assets_dir}
which rustup >/dev/null 2>&1
if [ ${?} -ne 0 ]; then
	rust_installer_script=${rust_assets_dir}/rust-installer.sh
	echo_info "Downloading ${rust_installer_script} ..."
	retry_if_fail curl --silent --show-error https://sh.rustup.rs --output ${rust_installer_script}
	chmod ${ASSET_SCRIPT_MODE} ${rust_installer_script}

	# The rust installation script may not return an error code if something goes wrong.
	# If so, this means that prefixing it with 'retry_if_fail' does no good.
	# The best that we can do is to check if 'rustc --version' runs after the installation.
	echo_info "Installing rust ..."
	${rust_installer_script} -y --no-modify-path

	echo_info "Adding rust to ${installation_manifest_file} ..."
	echo rust >> ${installation_manifest_file}
else
	grep -xq rust ${installation_manifest_file} >/dev/null 2>&1
	if [ ${?} -eq 0 ]; then
		echo_info "Updating rust ..."
		retry_if_fail rustup update
	fi
fi

grep -xq rust ${installation_manifest_file} >/dev/null 2>&1
if [ ${?} -eq 0 ]; then
	# Create or update the rust script for bash-environment.
	rust_vars_script=${rust_assets_dir}/rust-vars.sh
	echo_info "Creating ${rust_vars_script} ..."
	cat <<-'EOF' >| ${rust_vars_script}
	#!/usr/bin/env bash
	source ${HOME}/.cargo/env
	EOF
	chmod ${ASSET_SCRIPT_MODE} ${rust_vars_script}

	echo_info "Sourcing ${rust_vars_script} ..."
	source ${rust_vars_script}
fi

echo_info "Checking rust ..."
rustup --version || exit 1

# Install or update Ansible.
# Upgrading Ansible with pip is known to cause problems. Uninstall the old versions first.
if [ "$(pip list --disable-pip-version-check 2>/dev/null | awk '$1 == "ansible"')" ]; then
	echo_info "Uninstalling Ansible ..."
	retry_if_fail pip uninstall ansible --disable-pip-version-check --yes
fi
if [ "$(pip list --disable-pip-version-check 2>/dev/null | awk '$1 == "ansible-base"')" ]; then
	echo_info "Uninstalling Ansible base ..."
	retry_if_fail pip uninstall ansible-base --disable-pip-version-check --yes
fi
echo_info "Installing Ansible ..."
retry_if_fail pip install ansible --disable-pip-version-check

# Create the Ansible provisioning directory.
# This is where Ansible-related files will be stored.
ansible_assets_dir=${ASSETS_DIR}/ansible
create_dir_with_mode ${ASSET_DIR_MODE} ${ansible_assets_dir}

# Create the Ansible inventories directory.
ansible_inventories_dir=${ansible_assets_dir}/inventories
create_dir_with_mode ${ASSET_DIR_MODE} ${ansible_inventories_dir}

# Create the Ansible host variables for this system.
ansible_host_vars_dir=${ansible_inventories_dir}/host_vars
create_dir_with_mode ${ASSET_DIR_MODE} ${ansible_host_vars_dir}
ansible_host_vars_file=${ansible_host_vars_dir}/$(hostname).yml
echo_info "Creating ${ansible_host_vars_file} ..."
cat << EOF >| ${ansible_host_vars_file}
---
ansible_connection: ssh
ansible_host: 127.0.0.1
ansible_python_interpreter: $(PYENV_VERSION=system pyenv which python3)
ansible_user: $(whoami)
ansible_ssh_private_key_file: ${ssh_private_key_file}
EOF
chmod ${ASSET_FILE_MODE} ${ansible_host_vars_file}

# Create the Ansible group variables for this system.
ansible_group_vars_dir=${ansible_inventories_dir}/group_vars
create_dir_with_mode ${ASSET_DIR_MODE} ${ansible_group_vars_dir}
ansible_group_vars_file=${ansible_group_vars_dir}/dev_sys.yml
echo_info "Creating ${ansible_group_vars_file} ..."
cat << EOF >| ${ansible_group_vars_file}
---
EOF
chmod ${ASSET_FILE_MODE} ${ansible_group_vars_file}

# Determine if the Ansible bash-environment role needs to run its "install" script.
# The "install" script only needs to be is run if bash-environment changes.
# If bash-environment is being managed by this script (not externally),
#   then the Ansible bash-environment role will detect changes to bash-environment. Nothing is done here.
# If bash-environment is being managed externally,
#   then changes to bash-environment are detected with hashes of the directory's contents. That is done here.
bash_environment_run_install=false
if [ ${BASH_ENVIRONMENT_MANAGED_EXTERNALLY} == true ]; then
	cd ${BASH_ENVIRONMENT_DIR}
	echo_info "Computing the hash of ${BASH_ENVIRONMENT_DIR} ..."
	bash_environment_hash=$(find . -type f | sort | xargs sha1sum | sha1sum | awk '{ print $1}')

	bash_environment_previous_hash_script=${ASSETS_DIR}/bash-environment-previous-hash.sh
	if [ -f ${bash_environment_previous_hash_script} ]; then
		echo_info "Sourcing ${bash_environment_previous_hash_script} ..."
		source ${bash_environment_previous_hash_script}
		if [ "${bash_environment_hash}" != "${bash_environment_previous_hash}" ]; then
			bash_environment_run_install=true
		fi
	else
		bash_environment_run_install=true
	fi

	echo_info "Creating ${bash_environment_previous_hash_script} ..."
	cat <<-EOF >| ${bash_environment_previous_hash_script}
	#!/usr/bin/env bash
	bash_environment_previous_hash=${bash_environment_hash}
	EOF
	chmod ${ASSET_SCRIPT_MODE} ${bash_environment_previous_hash_script}
fi
echo_info "bash_environment_run_install = ${bash_environment_run_install}"

# Add the bash-environment variables to the Ansible group variables.
echo_info "Adding the bash-environment variables to ${ansible_group_vars_file} ..."
cat << EOF >> ${ansible_group_vars_file}
bash_environment_dir: ${BASH_ENVIRONMENT_DIR}
bash_environment_managed_externally: ${BASH_ENVIRONMENT_MANAGED_EXTERNALLY}
bash_environment_run_install: ${bash_environment_run_install}
EOF
if [ ! -z "${BASH_ENVIRONMENT_VERSION}" ]; then
	echo "bash_environment_version: '${BASH_ENVIRONMENT_VERSION}'" >> ${ansible_group_vars_file}
fi

# Create the Ansible inventory file.
ansible_inventory_file=${ansible_inventories_dir}/inventory.ini
echo_info "Creating ${ansible_inventory_file} ..."
cat << EOF >| ${ansible_inventory_file}
[dev_sys]
$(hostname)
EOF
chmod ${ASSET_FILE_MODE} ${ansible_inventory_file}

# Create the Ansible configuration file.
ansible_config_file=${ansible_assets_dir}/ansible.cfg
echo_info "Creating ${ansible_config_file} ..."
cat << EOF >| ${ansible_config_file}
[defaults]
force_color = True
inventory = ${ansible_inventory_file}
roles_path = ${ANSIBLE_DEV_SYS_DIR}/ansible/roles
EOF
chmod ${ASSET_FILE_MODE} ${ansible_config_file}
export ANSIBLE_CONFIG=${ansible_config_file}

echo_info "Running the Ansible playbook ..."
ansible-playbook ${ANSIBLE_DEV_SYS_DIR}/ansible/dev-sys.yml --tags ${ansible_tags} || exit 1

exit 0
