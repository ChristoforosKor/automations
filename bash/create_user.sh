#!/bin/bash

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/libs/ssh-dir-make.sh"
source "$SCRIPT_DIR/libs/ssh-keys-add.sh"

U=ansible
KEY='ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAXAsw5weT4qWVIxSyIWKNuEldjfAfGemyzBBYAhvIch ansible'
id "$U" >/dev/null 2>&1 || useradd -m -s /bin/bash "$U"
create_ssh_dir "$U" >/dev/null
add_ssh_keys -u "$U" "$KEY"

# Validate before installing. sudo ignores names containing a dot, so the
# temporary file is never active.
sudoers_tmp="$(mktemp "/etc/sudoers.d/.${U}.XXXXXX")"
trap 'rm -f -- "$sudoers_tmp"' EXIT
echo "$U ALL=(ALL) NOPASSWD:ALL" > "$sudoers_tmp"
chmod 440 "$sudoers_tmp"
visudo -cf "$sudoers_tmp"
mv -f -- "$sudoers_tmp" "/etc/sudoers.d/$U"
