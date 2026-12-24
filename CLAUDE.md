# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

`dev-sys.sh` self-provisions a development system: it bootstraps a private copy of Ansible, then runs `ansible/dev-sys.yml` against the local host. The target is an apt-based Linux system, run as the user being provisioned (not via `sudo`), who must have passwordless sudo.

## Testing

**Do not attempt to run or test this code on Windows or macOS; it can only be tested on Linux.** Running it is also not a harmless check: it upgrades apt packages, installs toolchains, and modifies `~/.ssh` and `~/.bashrc`. There is no automated test suite, build, or CI.

## Commands (on a provisioned Linux system)

```bash
./dev-sys.sh                # Reuse the tags saved from the last run (initially "always")
./dev-sys.sh git            # Apply specific playbook tags (space-separated); saved for later runs
```

`ansible-lint` is installed in the uv project at `~/.dev-sys/ansible-project`, so run it from there with `uv run ansible-lint <path>`. Set `ANSIBLE_CONFIG=~/.dev-sys/ansible-config/ansible.cfg` when invoking Ansible tools by hand.

### Running local or branch changes

By default, `dev-sys.sh` **does not run the working copy's playbook**. It clones the GitHub repository into `~/.dev-sys/ansible-dev-sys` and re-executes itself from there. To run something else:

- A pushed branch or tag: set `ANSIBLE_DEV_SYS_VERSION=<ref>` in the environment.
- A local working copy: create `~/.dev-sys/scripts/ansible-dev-sys-vars.sh` that sets `ANSIBLE_DEV_SYS_DIR=<path>` and `ANSIBLE_DEV_SYS_MANAGED_EXTERNALLY=true`. This disables the self-update.

The companion `bash-environment` repository has the same mechanism: `BASH_ENVIRONMENT_VERSION`, or `bash-environment-vars.sh` with `BASH_ENVIRONMENT_DIR` and `BASH_ENVIRONMENT_MANAGED_EXTERNALLY`.

## Architecture

### Bootstrap flow (`dev-sys.sh`)

1. Resolve and save tags, then set up a dedicated SSH key so that Ansible can connect to `127.0.0.1` over SSH.
2. Update apt and install git.
3. Self-update: clone the repository, generate a temporary update script, and `exec` it. That script swaps the directories and re-executes the new `dev-sys.sh` with `DEV_SYS_CALLED_FROM_SELF_UPDATE` set. Command-line arguments are not forwarded; tags survive only because they were saved in `dev-sys-vars.sh`.
4. Install build-essential, Rust, and uv, then a uv-managed Python and the uv project containing Ansible.
5. Generate the Ansible inventory, host/group variables, and `ansible.cfg` under `~/.dev-sys/ansible-config`, then run the playbook.

The generated group variables are the interface between the script and the roles. `local_bin_dir`, `installation_manifest`, and the `bash_environment_*` variables are defined there, not in the repository's Ansible files.

The `dev_sys` role installs `~/bin/dev-sys.sh`, which calls the generated `~/.dev-sys/scripts/dev-sys-proxy.sh`, which calls the real script.

### Installation manifest

`~/.dev-sys/installation-manifest.txt` records what dev-sys itself installed, as opposed to what was already on the system. Check for existence before installing, and add an entry only when dev-sys performed the installation. Both the script and the roles follow this.

### Roles

The roles are being migrated to a new structure. Only `bash_environment`, `dev_sys`, and `git` are migrated and enabled; the other roles are commented out in `ansible/dev-sys.yml` and use older patterns (including pyenv, which the script no longer installs). Use the migrated roles as the template, not the disabled ones. `ansible/old_roles` is not on the roles path.

Conventions in migrated roles:

- `tasks/main.yml` wraps everything in a block with `when: role_name not in roles_evaluated`, imports `tasks/install.yml`, then appends `role_name` to `roles_evaluated`. This prevents a role from being evaluated twice when it is also a dependency.
- Dependencies in `meta/main.yml` are therefore listed without a `when` condition.
- Modules use fully qualified names (`ansible.builtin.*`), and the manifest path comes from `{{ installation_manifest }}`.

## Conventions

- Shell scripts are indented with tabs. This is functional: the `<<-EOF` heredocs in `dev-sys.sh` rely on tab stripping.
- Files use LF line endings.
- The version appears in both `SCRIPT_VERSION` in `dev-sys.sh` and `README.md`; keep them in sync. `CHANGELOG.md` follows Keep a Changelog.
- Commit messages are prefixed with the issue number, e.g. `60 - Refactor`; branches are named like `60-Make-roles-check-for-existence-before-installation`.
