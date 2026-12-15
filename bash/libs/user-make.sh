#!/bin/bash
# Library — do NOT put executable logic at top level.

user_exists () {
    id -u "$1" &>/dev/null
}

create_user () {
    local name="$1"
    local skip_existing="$2"

    if user_exists "$name"; then
        if  [[ "$skip_existing" == "1" ]]; then
            echo "User $name already exists. Skipping user creation" >&2
        else
            echo "User $name already exists. Exiting" >&2;
            return 1
        fi
    else
        if ! useradd --system --user-group --shell /usr/sbin/nologin --no-create-home "$name"; then
            echo "Failed to create user $name" >&2
            return 1
        fi
    fi
    echo "$name"      
    return 0
}
