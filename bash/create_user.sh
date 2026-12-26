#!/bin/bash

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/libs/ssh-dir-make.sh"

U=ansible
KEY='ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAXAsw5weT4qWVIxSyIWKNuEldjfAfGemyzBBYAhvIch ansible'
id "$U" >/dev/null 2>&1 || useradd -m -s /bin/bash "$U"
ssh_dir="$(create_ssh_dir "$U")"
keys_file="$ssh_dir/authorized_keys"

# Add the key only if missing; keep any other keys.
if ! grep -qxF -- "$KEY" "$keys_file"; then
    # Do not join the key onto an unterminated last line.
    if [[ -s "$keys_file" && -n "$(tail -c 1 "$keys_file")" ]]; then
        echo >> "$keys_file"
    fi
    echo "$KEY" >> "$keys_file"
fi

# Validate before installing. sudo ignores names containing a dot, so the
# temporary file is never active.
sudoers_tmp="$(mktemp "/etc/sudoers.d/.${U}.XXXXXX")"
trap 'rm -f -- "$sudoers_tmp"' EXIT
echo "$U ALL=(ALL) NOPASSWD:ALL" > "$sudoers_tmp"
chmod 440 "$sudoers_tmp"
visudo -cf "$sudoers_tmp"
mv -f -- "$sudoers_tmp" "/etc/sudoers.d/$U"
