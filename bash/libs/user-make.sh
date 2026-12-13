#!/bin/bash
# Library — do NOT put executable logic at top level.

user_exists () {
    id -u "$1" &>/dev/null
}

create_user () {
    local name="$1"
    local skipExisting="$2"

    if [[ "$skipExisting" == "0" ]] && user_exists "$name"; then
        echo "User $name already exists. Skipping user creation" >&2
        return 2
    fi

    if ! useradd --system --user-group --shell /usr/sbin/nologin --no-create-home "$name"; then
        echo "Failed to create user $name" >&2
        return 1
    fi

    echo "$name"          # stdout = the created user's name
    return 0
}
