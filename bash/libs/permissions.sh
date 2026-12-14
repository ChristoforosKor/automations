#!/bin/bash
# Library — do NOT put executable logic at top level.

set_permissions () {
    if [[ $# -lt 3 ]]; then
        echo "Usage: set_permissions <parent_dir> <dir_permissions> <file_permissions> [exclude_dir]" >&2
        return 2
    fi

    local parent="$1"
    local dir_perm="$2"
    local file_perm="$3"
    local exclude_dir="$4"

    local prune=""
    if [[ ! -z "$exclude_dir" ]]; then
        prune=" -path $exclude_dir -prune "
    fi

    find parent -type f "$prune"
    if ! tar -xzf "$src" -C "$dest_dir"; then
        echo "tar failed for $src" >&2
        return 1
    fi

    echo "$src extracted into $dest_dir"
    return 0
}
