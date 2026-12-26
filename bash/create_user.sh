#!/bin/bash

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/libs/ssh-dir-make.sh"

U=ansible
KEY='ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAXAsw5weT4qWVIxSyIWKNuEldjfAfGemyzBBYAhvIch ansible'
id "$U" >/dev/null 2>&1 || useradd -m -s /bin/bash "$U"
ssh_dir="$(create_ssh_dir "$U")"
echo "$KEY" > "$ssh_dir/authorized_keys"
echo "$U ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/$U
chmod 440 /etc/sudoers.d/$U
visudo -cf /etc/sudoers.d/$U
