#!/bin/bash
# Library — do NOT put executable logic at top level.
# Source it and call add_ssh_keys, or run it directly with the same arguments.

_ssh_key_pattern='^(ssh-|ecdsa-|sk-)[^[:space:]]+[[:space:]]+[A-Za-z0-9+/]+=*([[:space:]]|$)'

_ssh_keys_usage () {
    cat <<'EOF'
Usage: add_ssh_keys [-u username] <public-key | file>...

Each argument is a quoted public key or a file with one public key per line.
Without -u, keys are added for the current user. Another user requires root.
The user's .ssh/authorized_keys must already exist; it is never created.
EOF
}

# _ssh_keys_collect <source_label>
# Validates the keys on stdin and appends them to the caller's "keys" array.
_ssh_keys_collect () {
    local label="$1" line number=0 count=0
    while IFS= read -r line || [[ -n "$line" ]]; do
        number=$((number + 1))
        line="${line%$'\r'}"
        line="${line#"${line%%[![:space:]]*}"}"
        [[ -z "$line" || "$line" == \#* ]] && continue
        # Never print the line itself: it could be part of a private key.
        if [[ ! "$line" =~ $_ssh_key_pattern ]] \
            || ! ssh-keygen -l -f - <<< "$line" >/dev/null 2>&1; then
            echo "Invalid public key in $label, line $number" >&2
            return 1
        fi
        keys+=("$line")
        count=$((count + 1))
    done
    if [[ $count -eq 0 ]]; then
        echo "No public keys found in $label" >&2
        return 1
    fi
}

# _ssh_key_append <keys_file> <public_key>
# Appends "<type> <base64> [comment]" unless an active entry already has the
# same key, whatever its comment or options. Prints "added" or "present".
_ssh_key_append () {
    if [[ $# -ne 2 || -z "$1" || -z "$2" ]]; then
        echo "Usage: _ssh_key_append <keys_file> <public_key>" >&2
        return 2
    fi

    local keys_file="$1" key="$2"
    local type blob rest
    read -r type blob rest <<< "$key"

    if [[ ! -f "$keys_file" || ! -r "$keys_file" ]]; then
        echo "Cannot read $keys_file" >&2
        return 1
    fi

    if awk -v type="$type" -v blob="$blob" '
        /^[[:space:]]*#/ { next }
        { for (i = 1; i < NF; i++) if ($i == type && $(i + 1) == blob) { found = 1; exit } }
        END { exit !found }' "$keys_file"; then
        echo "present"
        return 0
    fi

    # Do not join the key onto an unterminated last line.
    if [[ -s "$keys_file" && -n "$(tail -c 1 "$keys_file")" ]]; then
        echo >> "$keys_file" || return 1
    fi
    printf '%s\n' "$key" >> "$keys_file" || return 1
    echo "added"
}

# add_ssh_keys [-u username] <public-key | file>...
# Appends public keys to the user's authorized_keys (default: current user).
# Everything is validated first, so bad input changes nothing.
# Fails if .ssh or authorized_keys is missing; create them with create_ssh_dir.
add_ssh_keys () {
    local current_user target_user opt OPTARG OPTIND=1
    current_user="$(id -un)" || return 1
    target_user="$current_user"
    while getopts ':u:h' opt; do
        case "$opt" in
            u) target_user="$OPTARG" ;;
            h) _ssh_keys_usage; return 0 ;;
            *) _ssh_keys_usage >&2; return 2 ;;
        esac
    done
    shift $((OPTIND - 1))

    if [[ $# -eq 0 || -z "$target_user" ]]; then
        _ssh_keys_usage >&2
        return 2
    fi
    if [[ "$target_user" != "$current_user" && "$EUID" -ne 0 ]]; then
        echo "Adding keys for $target_user requires root" >&2
        return 1
    fi
    if ! command -v ssh-keygen >/dev/null 2>&1; then
        echo "ssh-keygen is required but not installed" >&2
        return 1
    fi

    local home_dir ssh_dir keys_file
    home_dir="$(getent passwd "$target_user" | cut -d: -f6)"
    if [[ -z "$home_dir" ]]; then
        echo "User $target_user does not exist or has no home directory" >&2
        return 1
    fi
    ssh_dir="${home_dir}/.ssh"
    keys_file="${ssh_dir}/authorized_keys"
    # The user controls these paths; do not let root follow links out of the home.
    if [[ -L "$ssh_dir" || -L "$keys_file" ]]; then
        echo "Refusing to follow symbolic link in $ssh_dir" >&2
        return 1
    fi
    if [[ ! -d "$ssh_dir" ]]; then
        echo "SSH directory does not exist: $ssh_dir" >&2
        return 1
    fi
    if [[ ! -f "$keys_file" ]]; then
        echo "File does not exist: $keys_file" >&2
        return 1
    fi

    local arg position=0
    local keys=()
    for arg in "$@"; do
        position=$((position + 1))
        if [[ "$arg" =~ $_ssh_key_pattern ]]; then
            _ssh_keys_collect "argument $position" <<< "$arg" || return 1
        elif [[ -f "$arg" && -r "$arg" ]]; then
            _ssh_keys_collect "$arg" < "$arg" || return 1
        else
            echo "Argument $position is neither a public key nor a readable file" >&2
            return 1
        fi
    done

    local key result added=0 present=0
    for key in "${keys[@]}"; do
        result="$(_ssh_key_append "$keys_file" "$key")" || return 1
        if [[ "$result" == "added" ]]; then
            added=$((added + 1))
        else
            present=$((present + 1))
        fi
    done
    echo "$keys_file: $added added, $present already present"
}

# Run only when executed directly, not when sourced.
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    add_ssh_keys "$@"
fi
