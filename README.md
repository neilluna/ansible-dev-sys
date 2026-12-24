# ansible-dev-sys

Version 1.0.0

Self-provision a development system using Ansible.

This script, `dev-sys.sh`, will install a private copy of Ansible and all its dependencies. It will then use Ansible to provision the system.

Ansible tags can be passed to `dev-sys.sh` as arguments. If no arguments are provided, `dev-sys.sh` assumes the tag `always` will be used.

As part of provisioning, `dev-sys.sh` installs bash-environment and makes changes to the user's `~/.bashrc` file. It also creates its own assets directory named `.dev-sys` in the user's home directory.

`dev-sys.sh` may take a while to complete. It is very verbose about its progress and uses color to differentiate its messages, warnings, and errors from Ansible and installation output.

## Prerequisites

- The user must have passwordless sudo.

## Use:

1. Log into the account that you wish to provision. No `sudo` allowed.
1. Download `dev-sys.sh` from the repository.
1. Make `dev-sys.sh` executable.
1. Run `dev-sys.sh`. Do not run `dev-sys.sh` via `sudo`. `root` can run `dev-sys.sh` if you wish to provision `root`.
