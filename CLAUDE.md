# CLAUDE.md

## Architecture

- ansible-dev-sys is not designed to keep a system up to date. Its primary use is to provision a new computer, not update it. The only exceptions are `sudo apt-get update` and `sudo apt-get upgrade`.

- Saved tags can't be removed from `dev-sys-vars.sh`. Tags can only be added to `dev-sys-vars.sh`.

- Ansible roles that are commented out or not mentioned in `ansible/dev-sys.yml` are out of date and need to be migrated.

- All roles that use `ansible.builtin.apt` should specify `force_apt_get: yes` as one of `ansible.builtin.apt`'s parameters.

## Conventions

- Use tabs for Bash script indentation.
- Use LF line endings.
- Keep lines to 120 characters or fewer, counting each tab as 4 characters. Markdown files are exempt.

## Important Caveats

- **Do not attempt to run or test this code.** There is no test suite, build, or CI. The developer will test it in a sandbox outside of this project.
