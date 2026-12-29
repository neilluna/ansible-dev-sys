# ansible-dev-sys

Version 1.0.0

A single script to effortlessly provision a Linux computer for software development.

The user only has to download and run one script, `dev-sys.sh`. It downloads the rest of the resources as needed.

ansible-dev-sys uses Ansible and comes with a library of Ansible roles to install and configure various software components.

## Prerequisites

- SSH must be installed on the computer. `dev-sys.sh` uses SSH to run Ansible.
- The user must have passwordless sudo.

## Usage

1. Log into the account that you wish to provision.
1. Download `dev-sys.sh` from this repository.
1. Make `dev-sys.sh` executable.
1. Run `dev-sys.sh` with zero or more Ansible tags as arguments.
   - Do not run `dev-sys.sh` via `sudo`. If you wish to provision as `root`, then log into `root` and run `dev-sys.sh`.

`dev-sys.sh` may take a while to complete. It is very verbose about its progress and uses color to distinguish its messages, warnings, and errors from Ansible and installation output.

### Available tags

The following Ansible tags are available as arguments to `dev-sys.sh`:

- `always` - Installs roles that always need to be installed. These include:
  - `bash_environment` - Installs bash-environment.
  - `dev_sys` - Installs dev-sys.sh into the local bin directory.
  - `git` - Installs git.

## How it works

`dev-sys.sh` creates its own assets directory named `~/.dev-sys`. It uses the `~/.dev-sys` directory to house Ansible and its configuration files, and to save state for later runs.

`dev-sys.sh` installs an ansible-dev-sys repository in the `~/.dev-sys` directory. It updates this repository on every run, and updates itself from this repository.

`dev-sys.sh` installs a private copy of Ansible in the `~/.dev-sys` directory. It uses this private copy to provision the computer.

Ansible tags can be passed to `dev-sys.sh` as arguments. If no tags are provided, `dev-sys.sh` uses the tag `always`.

`dev-sys.sh` installs a private bash-environment repository in the `~/.dev-sys` directory. It updates this repository on every run, and installs bash-environment from this repository on every run.

Even if `dev-sys.sh` is run multiple times, it does not reinstall or update software that is already installed on the computer. The exceptions are apt packages, which are upgraded on every run, and ansible-dev-sys and bash-environment, which are updated on every run.

## Developer's notes

### Externally managed ansible-dev-sys

- ansible-dev-sys can be configured to not update itself on every run. This is handy when developing ansible-dev-sys itself. The `--use-ext-ansible-dev-sys`, `--ignore-ext-ansible-dev-sys`, `--use-ansible-dev-sys-version`, and `--use-default-ansible-dev-sys-version` options are used for ansible-dev-sys development.

- If the `--use-ext-ansible-dev-sys` option is specified, `dev-sys.sh` assumes that this option's `<path>` argument points to an external ansible-dev-sys repository, one not managed by `dev-sys.sh`. With this option, `dev-sys.sh` won't use the private ansible-dev-sys repository it keeps in the `~/.dev-sys` directory. Instead, it uses the external ansible-dev-sys repository specified by `<path>`.
  - `dev-sys.sh` saves the ansible-dev-sys repository's location. It uses this saved location even if a later run doesn't specify the `--use-ext-ansible-dev-sys` option. If the `--ignore-ext-ansible-dev-sys` option is specified, `dev-sys.sh` will set the saved location to point back to the private ansible-dev-sys repository it keeps in the `~/.dev-sys` directory.

- If `dev-sys.sh` is using its private ansible-dev-sys repository, and the `--use-ansible-dev-sys-version` option is specified, it will change the branch of its private ansible-dev-sys repository to what is specified in the option's `<version>` argument.
  - `dev-sys.sh` saves the specified version. It uses this saved version even if a later run doesn't specify the `--use-ansible-dev-sys-version` option. If the `--use-default-ansible-dev-sys-version` option is specified, `dev-sys.sh` will set the private ansible-dev-sys repository back to its default branch.

### Externally managed bash-environment

- ansible-dev-sys can be configured to not update its private bash-environment repository on every run. This is handy when developing bash-environment itself. The `--use-ext-bash-environment`, `--ignore-ext-bash-environment`, `--use-bash-environment-version`, and `--use-default-bash-environment-version` options are used for bash-environment development.

- If the `--use-ext-bash-environment` option is specified, `dev-sys.sh` assumes that this option's `<path>` argument points to an external bash-environment repository, one not managed by `dev-sys.sh`. With this option, `dev-sys.sh` won't use the private bash-environment repository it keeps in the `~/.dev-sys` directory. Instead, it uses the external bash-environment repository specified by `<path>`.
  - `dev-sys.sh` saves the bash-environment repository's location. It uses this saved location even if a later run doesn't specify the `--use-ext-bash-environment` option. If the `--ignore-ext-bash-environment` option is specified, `dev-sys.sh` will set the saved location to point back to the private bash-environment repository it keeps in the `~/.dev-sys` directory.

- If `dev-sys.sh` is using its private bash-environment repository, and the `--use-bash-environment-version` option is specified, it will change the branch of its private bash-environment repository to what is specified in the option's `<version>` argument.
  - `dev-sys.sh` saves the specified version. It uses this saved version even if a later run doesn't specify the `--use-bash-environment-version` option. If the `--use-default-bash-environment-version` option is specified, `dev-sys.sh` will set the private bash-environment repository back to its default branch.
