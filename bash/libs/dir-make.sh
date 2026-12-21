#!/bin/bash
rootPath="/srv"

create_directory () {
    local path="${rootPath}/$1"
    local skipExisting="$2"

    if [[ "$skipExisting" == "0" && -d "$path" ]]; then
        echo "Directory $1 already exists. Exiting" >&2
        return 1
    fi

    mkdir -p "$path" || return 1
    echo "$path"
}

# Host-wide, root-only quarantine area for archive extraction and scanning.
# Idempotent. Kept outside /srv/<site> so site permission changes never touch it.
quarantineRoot="${QUARANTINE_ROOT:-/var/lib/automations/quarantine}"

create_quarantine_root () {
    install -d -m 700 -o root -g root "$quarantineRoot" || return 1
    echo "$quarantineRoot"
}
