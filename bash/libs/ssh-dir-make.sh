#!/bin/bash
# Library — do NOT put executable logic at top level.

# Creates ~/.ssh and ~/.ssh/authorized_keys for an existing user.
# Existing authorized_keys content is preserved. Must be run as root, or by the user for their own account.
create_ssh_dir () {
    if [[ $# -ne 1 || -z "$1" ]]; then
        echo "Usage: create_ssh_dir <username>" >&2
        return 2
    fi

    local name="$1"
    local group home_dir

    if ! group="$(id -gn -- "$name" 2>/dev/null)"; then
        echo "User $name does not exist" >&2
        return 1
    fi

    home_dir="$(getent passwd "$name" | cut -d: -f6)"
    if [[ -z "$home_dir" || ! -d "$home_dir" ]]; then
        echo "Home directory of user $name does not exist: $home_dir" >&2
        return 1
    fi

    local ssh_dir="${home_dir}/.ssh"
    local keys_file="${ssh_dir}/authorized_keys"

    # The user controls these paths; do not let root follow links out of the home.
    if [[ -L "$ssh_dir" || -L "$keys_file" ]]; then
        echo "Refusing to follow symbolic link in $ssh_dir" >&2
        return 1
    fi

    mkdir -p "$ssh_dir" || return 1
    touch "$keys_file" || return 1

    chown "${name}:${group}" "$ssh_dir" "$keys_file" || return 1
    chmod 700 "$ssh_dir" || return 1
    chmod 600 "$keys_file" || return 1

    echo "$ssh_dir"
}
