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
	echo "Options:"
	echo "      --help     Output this help information."
	echo "  -v, --version  Output the version."
	echo ""
	echo "ansible-dev-sys development options:"
	echo "  --use-ext-ansible-dev-sys <path>  Path to an external ansible-dev-sys."
	echo "  --ignore-ext-ansible-dev-sys      Don't use an external ansible-dev-sys."
	echo ""
	echo "  --use-ansible-dev-sys-version <version>"
	echo "      Version of ansible-dev-sys to use."
	echo "      Ignored if using an external ansible-dev-sys."
	echo "  --use-default-ansible-dev-sys-version"
	echo "      Use the default version of ansible-dev-sys."
	echo "      Ignored if using an external ansible-dev-sys."
	echo ""
	echo "bash-environment development options:"
	echo "  --use-ext-bash-environment <path>  Path to external bash-environment."
	echo "  --ignore-ext-bash-environment      Don't use an external bash-environment."
	echo ""
	echo "  --use-bash-environment-version <version>"
	echo "      Version of bash-environment to use."
	echo "      Ignored if using an external bash-environment."
	echo "  --use-default-bash-environment-version"
	echo "      Use the default version of bash-environment."
	echo "      Ignored if using an external bash-environment."
	echo ""
	echo "Arguments:"
	echo "  <tag> ...      Ansible playbook tags to apply during provisioning."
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
# Specify whether to use sudo when setting the mode.
# Valid values for use_sudo are "use_sudo", or any other value to indicate no sudo.
# Usage: create_dir use_sudo dir
function create_dir()
{
	local use_sudo=${1}
	local dir=${2}
	[ -d ${dir} ] && return
	echo_info "Creating ${dir} ..."
	if [ "${use_sudo}" = "use_sudo" ]; then
		sudo mkdir -p ${dir}
	else
		mkdir -p ${dir}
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
	create_dir dont_use_sudo ${dir}
	set_mode dont_use_sudo ${mode} ${dir}
}

# Check if a program exists and is executable by this user.
# Echo an error message and exit the script if the program does not exist or is not executable by this user.
# Usage: check_program program
function check_program()
{
	local program=${1}
	echo_info "Checking for program '${program}' ..."
	local full_path=$(type -P ${program})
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

# Add an entry to the installation manifest, if it is not already there.
# Usage: add_to_manifest entry
function add_to_manifest()
{
	local entry=${1}
	grep -Fxq "${entry}" ${INSTALLATION_MANIFEST_FILE} && return
	echo_info "Adding ${entry} to ${INSTALLATION_MANIFEST_FILE} ..."
	echo "${entry}" >> ${INSTALLATION_MANIFEST_FILE}
}

# Check that an external repository contains an expected file.
# Echo an error message and exit the script if it does not.
# Usage: check_external_repo name dir expected_file
function check_external_repo()
{
	local name=${1}
	local dir=${2}
	local expected_file=${3}
	echo_info "Checking for external ${name} at ${dir} ..."
	if [ ! -f "${dir}/${expected_file}" ]; then
		echo_error "Cannot find external ${name} at '${dir}'. '${expected_file}' is missing." >&2
		echo_error_and_exit "Use --use-ext-${name} to correct the path, or --ignore-ext-${name} to not use it." >&2
	fi
}

# Modes for provisioned directory and file assets.
# This will keep things private.
# Along with other things, these modes are also used for private keys and credentials.
readonly ASSET_NO_GROUP_OTHER_MODE=go-rwx
readonly ASSET_DIR_MODE=u+rwx,${ASSET_NO_GROUP_OTHER_MODE}
readonly ASSET_FILE_MODE=u+rw-x,${ASSET_NO_GROUP_OTHER_MODE}
readonly ASSET_SCRIPT_MODE=u+rwx,${ASSET_NO_GROUP_OTHER_MODE}

# Argument variables with default values.
use_ext_ansible_dev_sys=
ignore_ext_ansible_dev_sys=
use_ansible_dev_sys_version=
use_default_ansible_dev_sys_version=
use_ext_bash_environment=
ignore_ext_bash_environment=
use_bash_environment_version=
use_default_bash_environment_version=
ansible_tags=

# Parse the options using GNU getopt.
# On Mac OS X and FreeBSD, you have to install GNU getopt separately.
readonly ANSIBLE_DEV_SYS_OPTIONS="use-ext-ansible-dev-sys:,ignore-ext-ansible-dev-sys,"\
"use-ansible-dev-sys-version:,use-default-ansible-dev-sys-version"
readonly BASH_ENVIRONMENT_OPTIONS="use-ext-bash-environment:,ignore-ext-bash-environment,"\
"use-bash-environment-version:,use-default-bash-environment-version"
readonly GETOPT_SHORT_OPTIONS="v"
readonly GETOPT_LONG_OPTIONS="help,version,${ANSIBLE_DEV_SYS_OPTIONS},${BASH_ENVIRONMENT_OPTIONS}"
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
		--use-ext-ansible-dev-sys)
			use_ext_ansible_dev_sys="${2}"
			shift 2
			;;
		--ignore-ext-ansible-dev-sys)
			ignore_ext_ansible_dev_sys=true
			shift
			;;
		--use-ansible-dev-sys-version)
			use_ansible_dev_sys_version="${2}"
			shift 2
			;;
		--use-default-ansible-dev-sys-version)
			use_default_ansible_dev_sys_version=true
			shift
			;;
		--use-ext-bash-environment)
			use_ext_bash_environment="${2}"
			shift 2
			;;
		--ignore-ext-bash-environment)
			ignore_ext_bash_environment=true
			shift
			;;
		--use-bash-environment-version)
			use_bash_environment_version="${2}"
			shift 2
			;;
		--use-default-bash-environment-version)
			use_default_bash_environment_version=true
			shift
			;;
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
if [ ! -z "${use_ext_ansible_dev_sys}" ] && [ ! -z "${ignore_ext_ansible_dev_sys}" ]; then
	echo_error_and_exit "Cannot specify both an external ansible-dev-sys and ignore it." >&2
fi
if [ ! -z "${use_ext_bash_environment}" ] && [ ! -z "${ignore_ext_bash_environment}" ]; then
	echo_error_and_exit "Cannot specify both an external bash-environment and ignore it." >&2
fi
if [ ! -z "${use_ansible_dev_sys_version}" ] && [ ! -z "${use_default_ansible_dev_sys_version}" ]; then
	echo_error_and_exit "Cannot specify both a specific and the default version of ansible-dev-sys." >&2
fi
if [ ! -z "${use_bash_environment_version}" ] && [ ! -z "${use_default_bash_environment_version}" ]; then
	echo_error_and_exit "Cannot specify both a specific and the default version of bash-environment." >&2
fi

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

# Create the local bin directory.
echo_info "Determining where the local bin directory is ..."
readonly LOCAL_BIN_DIR="$(systemd-path user-binaries)" || exit 1
create_dir dont_use_sudo ${LOCAL_BIN_DIR}

# Create the dev-sys assets directory.
readonly ASSETS_DIR=${HOME}/.dev-sys
create_dir_with_mode ${ASSET_DIR_MODE} ${ASSETS_DIR}

# Create the script assets directory.
readonly SCRIPT_ASSETS_DIR=${ASSETS_DIR}/scripts
create_dir_with_mode ${ASSET_DIR_MODE} ${SCRIPT_ASSETS_DIR}

# Retrieve the saved Ansible tags.
saved_ansible_tags=always
readonly DEV_SYS_VARS_SCRIPT=${SCRIPT_ASSETS_DIR}/dev-sys-vars.sh
if [ -f ${DEV_SYS_VARS_SCRIPT} ]; then
	echo_info "Sourcing ${DEV_SYS_VARS_SCRIPT} ..."
	source ${DEV_SYS_VARS_SCRIPT}
fi

# Merge the saved Ansible tags with the ones provided on the command line.
# tr puts each tag on a new line.
# awk is used to trim whitespace, remove empty lines, and remove duplicates.
# paste combines the unique tags back into a comma-separated list.
ansible_tags=$(
	printf '%s,%s\n' "$saved_ansible_tags" "$ansible_tags" |
	tr ',' '\n' |
	awk '{$1=$1} NF && !seen[$0]++' |
	paste -sd, -
)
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

# Create the SSH assets directory.
readonly SSH_ASSETS_DIR=${ASSETS_DIR}/ssh
create_dir_with_mode ${ASSET_DIR_MODE} ${SSH_ASSETS_DIR}

# Create the SSH keys used to run commands as the dev-sys user.
readonly SSH_KEY_BASENAME=id_dev-sys
readonly SSH_PRIVATE_KEY_FILE=${SSH_ASSETS_DIR}/${SSH_KEY_BASENAME}
readonly SSH_PUBLIC_KEY_FILE=${SSH_ASSETS_DIR}/${SSH_KEY_BASENAME}.pub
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
grep -qFx "${SSH_PUBLIC_KEY_CONTENTS}" ${SSH_AUTHORIZED_KEYS_FILE}
if [ ${?} -ne 0 ]; then
	# If the file does not end with a LF, add one so that the new key is not appended to the last line.
	if [ -n "$(tail -c 1 ${SSH_AUTHORIZED_KEYS_FILE})" ]; then
		echo_info "Adding the missing newline to ${SSH_AUTHORIZED_KEYS_FILE} ..."
		echo >> ${SSH_AUTHORIZED_KEYS_FILE}
	fi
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
	# If the file does not end with a LF, add one so that the new entries are not appended to the last line.
	if [ -n "$(tail -c 1 ${SSH_KNOWN_HOSTS_FILE})" ]; then
		echo_info "Adding the missing newline to ${SSH_KNOWN_HOSTS_FILE} ..."
		echo >> ${SSH_KNOWN_HOSTS_FILE}
	fi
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

dpkg-query -W -f='${Status}' software-properties-common 2>/dev/null | grep -qFx "install ok installed"
if [ ${?} -ne 0 ]; then
	echo_info "Installing software-properties-common ..."
	retry_if_fail sudo ${DEBIAN_FRONTEND_VAR} apt-get install software-properties-common ${APT_GET_OPTIONS}

	add_to_manifest software-properties-common
fi

type -P git >/dev/null
if [ ${?} -ne 0 ]; then
	echo_info "Installing git ..."
	retry_if_fail sudo ${DEBIAN_FRONTEND_VAR} apt-get install git ${APT_GET_OPTIONS}

	add_to_manifest git
fi

type -P curl >/dev/null
if [ ${?} -ne 0 ]; then
	echo_info "Installing curl ..."
	retry_if_fail sudo ${DEBIAN_FRONTEND_VAR} apt-get install curl ${APT_GET_OPTIONS}

	add_to_manifest curl
fi

# Where is ansible-dev-sys, and is it being managed externally?
ansible_dev_sys_managed_externally=false
ansible_dev_sys_dir=${ASSETS_DIR}/ansible-dev-sys
readonly ANSIBLE_DEV_SYS_VARS_SCRIPT=${SCRIPT_ASSETS_DIR}/ansible-dev-sys-vars.sh
if [ -f ${ANSIBLE_DEV_SYS_VARS_SCRIPT} ]; then
	echo_info "Sourcing ${ANSIBLE_DEV_SYS_VARS_SCRIPT} ..."
	source ${ANSIBLE_DEV_SYS_VARS_SCRIPT}
fi
if [ ! -z "${use_ext_ansible_dev_sys}" ]; then
	ansible_dev_sys_managed_externally=true
	ansible_dev_sys_dir=${use_ext_ansible_dev_sys}
elif [ ! -z "${ignore_ext_ansible_dev_sys}" ]; then
	ansible_dev_sys_managed_externally=false
	ansible_dev_sys_dir=${ASSETS_DIR}/ansible-dev-sys
fi
if [ "${ansible_dev_sys_managed_externally}" == true ]; then
	# The path must be absolute because this script changes directories before using it.
	ansible_dev_sys_dir=$(realpath --canonicalize-missing --no-symlinks "${ansible_dev_sys_dir}") || exit 1
	check_external_repo ansible-dev-sys "${ansible_dev_sys_dir}" ansible/dev-sys.yml
fi
if [ ! -z "${use_ansible_dev_sys_version}" ]; then
	ansible_dev_sys_version=${use_ansible_dev_sys_version}
elif [ ! -z "${use_default_ansible_dev_sys_version}" ]; then
	unset ansible_dev_sys_version
fi
echo_info "Creating ${ANSIBLE_DEV_SYS_VARS_SCRIPT} ..."
cat << EOF >| ${ANSIBLE_DEV_SYS_VARS_SCRIPT}
#!/usr/bin/env bash
ansible_dev_sys_managed_externally=${ansible_dev_sys_managed_externally}
ansible_dev_sys_dir=${ansible_dev_sys_dir}
EOF
readonly ANSIBLE_DEV_SYS_MANAGED_EXTERNALLY=${ansible_dev_sys_managed_externally}
readonly ANSIBLE_DEV_SYS_DIR=${ansible_dev_sys_dir}
if [ ! -z "${ansible_dev_sys_version}" ]; then
	echo ansible_dev_sys_version=${ansible_dev_sys_version} >> ${ANSIBLE_DEV_SYS_VARS_SCRIPT}
	readonly ANSIBLE_DEV_SYS_VERSION=${ansible_dev_sys_version}
fi

# Where is bash-environment, and is it being managed externally?
bash_environment_managed_externally=false
bash_environment_dir=${ASSETS_DIR}/bash-environment
readonly BASH_ENVIRONMENT_VARS_SCRIPT=${SCRIPT_ASSETS_DIR}/bash-environment-vars.sh
if [ -f ${BASH_ENVIRONMENT_VARS_SCRIPT} ]; then
	echo_info "Sourcing ${BASH_ENVIRONMENT_VARS_SCRIPT} ..."
	source ${BASH_ENVIRONMENT_VARS_SCRIPT}
fi
if [ ! -z ${use_ext_bash_environment} ]; then
	bash_environment_managed_externally=true
	bash_environment_dir=${use_ext_bash_environment}
fi
if [ ! -z ${ignore_ext_bash_environment} ]; then
	bash_environment_managed_externally=false
	bash_environment_dir=${ASSETS_DIR}/bash-environment
fi
if [ "${bash_environment_managed_externally}" == true ]; then
	# The path must be absolute because this script changes directories before using it.
	bash_environment_dir=$(realpath --canonicalize-missing --no-symlinks "${bash_environment_dir}") || exit 1
	check_external_repo bash-environment "${bash_environment_dir}" bashenv.sh
fi
if [ ! -z "${use_bash_environment_version}" ]; then
	bash_environment_version=${use_bash_environment_version}
elif [ ! -z "${use_default_bash_environment_version}" ]; then
	unset bash_environment_version
fi
echo_info "Creating ${BASH_ENVIRONMENT_VARS_SCRIPT} ..."
cat << EOF >| ${BASH_ENVIRONMENT_VARS_SCRIPT}
bash_environment_managed_externally=${bash_environment_managed_externally}
bash_environment_dir=${bash_environment_dir}
EOF
readonly BASH_ENVIRONMENT_MANAGED_EXTERNALLY=${bash_environment_managed_externally}
readonly BASH_ENVIRONMENT_DIR=${bash_environment_dir}
if [ ! -z "${bash_environment_version}" ]; then
	echo bash_environment_version=${bash_environment_version} >> ${BASH_ENVIRONMENT_VARS_SCRIPT}
	readonly BASH_ENVIRONMENT_VERSION=${bash_environment_version}
fi

# If ansible-dev-sys is being managed by this script (not externally), then install or update it.
if [ ${ANSIBLE_DEV_SYS_MANAGED_EXTERNALLY} == false ]; then
	readonly ANSIBLE_DEV_SYS_UPDATE_SCRIPT=${SCRIPT_ASSETS_DIR}/ansible-dev-sys-update.sh
	if [ -z "${DEV_SYS_CALLED_FROM_SELF_UPDATE}" ]; then

		# Clone a new copy of ansible-dev-sys.
		readonly NEW_ANSIBLE_DEV_SYS_DIR=${ASSETS_DIR}/new-ansible-dev-sys
		readonly ANSIBLE_DEV_SYS_URL=https://github.com/neilluna/ansible-dev-sys.git
		# A previous run may have been interrupted after cloning. If so, git clone would fail on the leftover directory.
		if [ -d ${NEW_ANSIBLE_DEV_SYS_DIR} ]; then
			echo_info "Removing leftover ${NEW_ANSIBLE_DEV_SYS_DIR} ..."
			rm -rf ${NEW_ANSIBLE_DEV_SYS_DIR} || exit 1
		fi
		echo_info "Cloning ${ANSIBLE_DEV_SYS_URL} to ${NEW_ANSIBLE_DEV_SYS_DIR} ..."
		retry_if_fail git clone ${ANSIBLE_DEV_SYS_URL} ${NEW_ANSIBLE_DEV_SYS_DIR}
		if [ ! -z "${ANSIBLE_DEV_SYS_VERSION}" ]; then
			pushd ${NEW_ANSIBLE_DEV_SYS_DIR} >/dev/null
			echo_info "Switching to branch ${ANSIBLE_DEV_SYS_VERSION} ..."
			git checkout ${ANSIBLE_DEV_SYS_VERSION} || exit 1
			popd >/dev/null
		fi
		readonly NEW_DEV_SYS_SCRIPT=${NEW_ANSIBLE_DEV_SYS_DIR}/dev-sys.sh
		chmod -R ${ASSET_NO_GROUP_OTHER_MODE} ${NEW_ANSIBLE_DEV_SYS_DIR}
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
		echo -e "${CYAN}Executing \${DEV_SYS_SCRIPT} ...${RESET}"
		EOF
		cat <<-'EOF' >> ${ANSIBLE_DEV_SYS_UPDATE_SCRIPT}
		DEV_SYS_CALLED_FROM_SELF_UPDATE=not_blank exec bash "${DEV_SYS_SCRIPT}"
		EOF
		set_mode dont_use_sudo ${ASSET_SCRIPT_MODE} ${ANSIBLE_DEV_SYS_UPDATE_SCRIPT}
		echo_info "Executing ${ANSIBLE_DEV_SYS_UPDATE_SCRIPT} ..."
		exec bash "${ANSIBLE_DEV_SYS_UPDATE_SCRIPT}"
	else
		echo_info "Removing ${ANSIBLE_DEV_SYS_UPDATE_SCRIPT} ..."
		rm -f ${ANSIBLE_DEV_SYS_UPDATE_SCRIPT}
	fi
fi

# Create a proxy to the dev-sys.sh in ansible-dev-sys.
# This may not be the script that is currently running.
readonly DEV_SYS_PROXY_SCRIPT=${SCRIPT_ASSETS_DIR}/dev-sys-proxy.sh
echo_info "Creating ${DEV_SYS_PROXY_SCRIPT} ..."
cat << EOF >| ${DEV_SYS_PROXY_SCRIPT}
#!/usr/bin/env bash
readonly DEV_SYS_SCRIPT=${ANSIBLE_DEV_SYS_DIR}/dev-sys.sh
if [ ! -f "\${DEV_SYS_SCRIPT}" ]; then
	echo -e "${RED}dev-sys.sh: Error: Cannot find '\${DEV_SYS_SCRIPT}'.${RESET}" >&2
	echo -e "${RED}If ansible-dev-sys was moved, run this from its new location:${RESET}" >&2
	echo -e "${RED}  bash ./dev-sys.sh --use-ext-ansible-dev-sys .${RESET}" >&2
	echo -e "${RED}To stop using an external ansible-dev-sys, run any copy of dev-sys.sh with:${RESET}" >&2
	echo -e "${RED}  --ignore-ext-ansible-dev-sys${RESET}" >&2
	exit 1
fi
exec bash "\${DEV_SYS_SCRIPT}" "\${@}"
EOF
set_mode dont_use_sudo ${ASSET_SCRIPT_MODE} ${DEV_SYS_PROXY_SCRIPT}

# build-essential is needed for compiling certain software from source, such as Rust targets.
dpkg-query -W -f='${Status}' build-essential 2>/dev/null | grep -qFx "install ok installed"
if [ ${?} -ne 0 ]; then
	echo_info "Installing build-essential ..."
	retry_if_fail sudo ${DEBIAN_FRONTEND_VAR} apt-get install build-essential ${APT_GET_OPTIONS}

	add_to_manifest build-essential
fi

# A Rust toolchain is needed for compiling certain software from source,
# such as some UV Python distributions and Ansible prerequisite cryptography.
# Rust may be installed, but not in the PATH if the shell startup files have not been loaded.
if [ -f ${HOME}/.cargo/env ]; then
	echo_info "Sourcing ${HOME}/.cargo/env ..."
	source ${HOME}/.cargo/env
fi
type -P rustup >/dev/null
if [ ${?} -ne 0 ]; then
	readonly RUST_ASSETS_DIR=${ASSETS_DIR}/rust
	create_dir_with_mode ${ASSET_DIR_MODE} ${RUST_ASSETS_DIR}

	readonly RUST_CURL_OPTIONS="--silent --show-error --fail"
	readonly RUST_INSTALLER_URL="https://sh.rustup.rs"
	readonly RUST_INSTALLER_SCRIPT=${RUST_ASSETS_DIR}/rustup-init.sh
	echo_info "Downloading ${RUST_INSTALLER_SCRIPT} ..."
	retry_if_fail curl ${RUST_CURL_OPTIONS} ${RUST_INSTALLER_URL} --output ${RUST_INSTALLER_SCRIPT}
	set_mode dont_use_sudo ${ASSET_SCRIPT_MODE} ${RUST_INSTALLER_SCRIPT}

	# The rust installation script may not return an error code if something goes wrong.
	# If so, this means that prefixing it with 'retry_if_fail' does no good.
	echo_info "Installing Rust ..."
	${RUST_INSTALLER_SCRIPT} --yes --quiet
	echo_info "Sourcing ${HOME}/.cargo/env ..."
	source ${HOME}/.cargo/env

	# Verify the installation by compiling a simple Hello World program.
	readonly HELLO_RS=${RUST_ASSETS_DIR}/hello.rs
	readonly HELLO_BIN=${RUST_ASSETS_DIR}/hello
	echo_info "Verifying the Rust installation ..."
	echo 'fn main() { println!("Hello World"); }' > ${HELLO_RS}
	set_mode dont_use_sudo ${ASSET_FILE_MODE} ${HELLO_RS}
	rustc ${HELLO_RS} -o ${HELLO_BIN}
	set_mode dont_use_sudo ${ASSET_SCRIPT_MODE} ${HELLO_BIN}
	${HELLO_BIN} || exit 1

	add_to_manifest rust
fi

# UV is used to manage Python distributions.
# UV may be installed, but not in the PATH if the shell startup files have not been loaded.
if [ -f ${HOME}/.local/bin/env ]; then
	echo_info "Sourcing ${HOME}/.local/bin/env ..."
	source ${HOME}/.local/bin/env
fi
type -P uv >/dev/null
if [ ${?} -ne 0 ]; then
	readonly UV_ASSETS_DIR=${ASSETS_DIR}/uv
	create_dir_with_mode ${ASSET_DIR_MODE} ${UV_ASSETS_DIR}

	readonly UV_CURL_OPTIONS="--location --silent --show-error --fail"
	readonly UV_INSTALLER_URL="https://astral.sh/uv/install.sh"
	readonly UV_INSTALLER_SCRIPT=${UV_ASSETS_DIR}/uv-installer.sh
	echo_info "Downloading ${UV_INSTALLER_SCRIPT} ..."
	retry_if_fail curl ${UV_CURL_OPTIONS} ${UV_INSTALLER_URL} --output ${UV_INSTALLER_SCRIPT}
	set_mode dont_use_sudo ${ASSET_SCRIPT_MODE} ${UV_INSTALLER_SCRIPT}

	# The uv installation script may not return an error code if something goes wrong.
	# If so, this means that prefixing it with 'retry_if_fail' does no good.
	echo_info "Installing UV ..."
	${UV_INSTALLER_SCRIPT} --quiet
	echo_info "Sourcing ${HOME}/.local/bin/env ..."
	source ${HOME}/.local/bin/env

	# Verify the installation.
	echo_info "Verifying the UV installation ..."
	uv --version || exit 1

	add_to_manifest uv
fi

# Install an isolated instance of Python for use by the dev-sys tools and Ansible.
readonly PYTHON_VERSION=3.15
uv python find --managed-python ${PYTHON_VERSION} >/dev/null 2>&1
if [ ${?} -ne 0 ]; then
	echo_info "Installing Python ${PYTHON_VERSION} for the UV Ansible project ..."
	retry_if_fail uv python install ${PYTHON_VERSION}

	add_to_manifest python-${PYTHON_VERSION}
fi

# Create a project for Ansible, and install it.
readonly ANSIBLE_PROJECT_DIR=${ASSETS_DIR}/ansible-project
if [ ! -d ${ANSIBLE_PROJECT_DIR} ]; then
	create_dir_with_mode ${ASSET_DIR_MODE} ${ANSIBLE_PROJECT_DIR}
	pushd ${ANSIBLE_PROJECT_DIR} >/dev/null 2>&1
	uv init --bare || exit 1
	uv python pin ${PYTHON_VERSION} || exit 1
	uv add ansible || exit 1
	uv add ansible-lint jmespath netaddr || exit 1
	popd >/dev/null 2>&1
	chmod -R ${ASSET_NO_GROUP_OTHER_MODE} ${ANSIBLE_PROJECT_DIR}
fi

# Create the Ansible configuration directory.
# This is where Ansible-related files will be stored.
readonly ANSIBLE_CONFIG_DIR=${ASSETS_DIR}/ansible-config
create_dir_with_mode ${ASSET_DIR_MODE} ${ANSIBLE_CONFIG_DIR}

# Create the Ansible inventories directory.
readonly ANSIBLE_INVENTORIES_DIR=${ANSIBLE_CONFIG_DIR}/inventories
create_dir_with_mode ${ASSET_DIR_MODE} ${ANSIBLE_INVENTORIES_DIR}

# Create the Ansible host variables for this system.
readonly ANSIBLE_HOST_VARS_DIR=${ANSIBLE_INVENTORIES_DIR}/host_vars
create_dir_with_mode ${ASSET_DIR_MODE} ${ANSIBLE_HOST_VARS_DIR}
readonly ANSIBLE_HOST_VARS_FILE=${ANSIBLE_HOST_VARS_DIR}/$(hostname).yml
echo_info "Creating ${ANSIBLE_HOST_VARS_FILE} ..."
cat << EOF >| ${ANSIBLE_HOST_VARS_FILE}
---
ansible_connection: ssh
ansible_host: 127.0.0.1
ansible_python_interpreter: "{{ ansible_playbook_python }}"
ansible_user: $(whoami)
ansible_ssh_private_key_file: ${SSH_PRIVATE_KEY_FILE}
EOF
set_mode dont_use_sudo ${ASSET_FILE_MODE} ${ANSIBLE_HOST_VARS_FILE}

# Create the Ansible group variables for this system.
readonly ANSIBLE_GROUP_VARS_DIR=${ANSIBLE_INVENTORIES_DIR}/group_vars
create_dir_with_mode ${ASSET_DIR_MODE} ${ANSIBLE_GROUP_VARS_DIR}
readonly ANSIBLE_GROUP_VARS_FILE=${ANSIBLE_GROUP_VARS_DIR}/dev_sys.yml
echo_info "Creating ${ANSIBLE_GROUP_VARS_FILE} ..."
cat << EOF >| ${ANSIBLE_GROUP_VARS_FILE}
---
local_bin_dir: ${LOCAL_BIN_DIR}
installation_manifest: ${INSTALLATION_MANIFEST_FILE}
EOF
set_mode dont_use_sudo ${ASSET_FILE_MODE} ${ANSIBLE_GROUP_VARS_FILE}

# The Ansible bash-environment role runs "bashenv.sh install" if bash-environment has changed since the last successful
# install. To detect changes, it compares the current hash to the one that it saved after the last successful install.
# If bash-environment is being managed by this script (not externally), then the role uses the Git commit hash.
# If bash-environment is being managed externally, then a hash of the directory's contents is used. That is done here.
bash_environment_hash=
if [ ${BASH_ENVIRONMENT_MANAGED_EXTERNALLY} == true ]; then
	pushd ${BASH_ENVIRONMENT_DIR} >/dev/null
	echo_info "Computing the hash of ${BASH_ENVIRONMENT_DIR} ..."
	bash_environment_hash=$(find . -type f | sort | xargs sha1sum | sha1sum | awk '{ print $1}')
	popd >/dev/null
fi
readonly BASH_ENVIRONMENT_HASH=${bash_environment_hash}

# Retrieve the hash from the last successful install. The Ansible bash-environment role creates this script.
bash_environment_previous_hash=
readonly BASH_ENVIRONMENT_PREVIOUS_HASH_SCRIPT=${SCRIPT_ASSETS_DIR}/bash-environment-previous-hash.sh
if [ -f ${BASH_ENVIRONMENT_PREVIOUS_HASH_SCRIPT} ]; then
	echo_info "Sourcing ${BASH_ENVIRONMENT_PREVIOUS_HASH_SCRIPT} ..."
	source ${BASH_ENVIRONMENT_PREVIOUS_HASH_SCRIPT}
fi

# Add the bash-environment variables to the Ansible group variables.
echo_info "Adding the bash-environment variables to ${ANSIBLE_GROUP_VARS_FILE} ..."
cat << EOF >> ${ANSIBLE_GROUP_VARS_FILE}
bash_environment_dir: ${BASH_ENVIRONMENT_DIR}
bash_environment_managed_externally: ${BASH_ENVIRONMENT_MANAGED_EXTERNALLY}
bash_environment_hash: '${BASH_ENVIRONMENT_HASH}'
bash_environment_previous_hash: '${bash_environment_previous_hash}'
bash_environment_previous_hash_script: ${BASH_ENVIRONMENT_PREVIOUS_HASH_SCRIPT}
EOF
if [ ! -z "${BASH_ENVIRONMENT_VERSION}" ]; then
	echo "bash_environment_version: '${BASH_ENVIRONMENT_VERSION}'" >> ${ANSIBLE_GROUP_VARS_FILE}
fi

# Create the Ansible inventory file.
readonly ANSIBLE_INVENTORY_FILE=${ANSIBLE_INVENTORIES_DIR}/inventory.ini
echo_info "Creating ${ANSIBLE_INVENTORY_FILE} ..."
cat << EOF >| ${ANSIBLE_INVENTORY_FILE}
[dev_sys]
$(hostname)
EOF
set_mode dont_use_sudo ${ASSET_FILE_MODE} ${ANSIBLE_INVENTORY_FILE}

# Create the Ansible configuration file.
readonly ANSIBLE_CONFIG_FILE=${ANSIBLE_CONFIG_DIR}/ansible.cfg
echo_info "Creating ${ANSIBLE_CONFIG_FILE} ..."
cat << EOF >| ${ANSIBLE_CONFIG_FILE}
[defaults]
force_color = True
inventory = ${ANSIBLE_INVENTORY_FILE}
roles_path = ${ANSIBLE_DEV_SYS_DIR}/ansible/roles
EOF
set_mode dont_use_sudo ${ASSET_FILE_MODE} ${ANSIBLE_CONFIG_FILE}
export ANSIBLE_CONFIG=${ANSIBLE_CONFIG_FILE}

pushd ${ANSIBLE_PROJECT_DIR} >/dev/null 2>&1
readonly ANSIBLE_PLAYBOOK=${ANSIBLE_DEV_SYS_DIR}/ansible/dev-sys.yml
readonly ANSIBLE_CMD="uv run ansible-playbook ${ANSIBLE_PLAYBOOK} --tags ${ansible_tags}"
echo_info "Running the Ansible playbook ..."
${ANSIBLE_CMD} || exit 1
popd >/dev/null

exit 0
