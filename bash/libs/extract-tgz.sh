#!/bin/bash
# Library — do NOT put executable logic at top level.

extract_tgz () {
    if [[ $# -lt 2 ]]; then
        echo "Usage: extract_tgz <archive_path_or_name> <target_dir>" >&2
        return 2
    fi

    local src="$1"
    local dest_dir="$2"

    # If caller gave a bare name, assume it lives in /tmp
    if [[ "$src" != */* ]]; then
        src="/tmp/${src}"
    fi

    if [[ ! -f "$src" ]]; then
        echo "Archive not found or not a regular file: $src" >&2
        return 1
    fi

    if [[ ! -d "$dest_dir" ]]; then
        echo "Target directory does not exist: $dest_dir" >&2
        return 1
    fi

    if ! tar -xzf "$src" -C "$dest_dir"; then
        echo "tar failed for $src" >&2
        return 1
    fi

    echo "$src extracted into $dest_dir"
    return 0
}
