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
