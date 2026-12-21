#!/bin/bash
# Library — do NOT put executable logic at top level.

# Root-owned quarantine area created by create_quarantine_root (dir-make.sh),
# outside the web root and runner state. Mount it noexec,nosuid,nodev if possible.
quarantineRoot="${QUARANTINE_ROOT:-/var/lib/automations/quarantine}"

# Keyring (binary, gpg --export format) holding the only keys allowed to sign
# backup archives. Must be root-owned and not group/world-writable.
trustedKeyring="${TRUSTED_KEYRING:-/etc/automations/trusted-keys.gpg}"

# Reject unsafe archive members: absolute paths, '..' components, and anything
# that is not a regular file or directory (symlinks, hardlinks, devices, ...).
_tgz_check_members () {
    local src="$1"
    local line type path

    while IFS= read -r line; do
        type="${line:0:1}"
        if [[ "$type" != "-" && "$type" != "d" ]]; then
            echo "Unsupported archive member type '$type': $line" >&2
            return 1
        fi
    done < <(tar -tvzf "$src") || return 1

    while IFS= read -r path; do
        if [[ "$path" == /* || "$path" == ".." || "$path" == ../* \
              || "$path" == */../* || "$path" == */.. ]]; then
            echo "Unsafe path in archive: $path" >&2
            return 1
        fi
    done < <(tar -tzf "$src") || return 1
    return 0
}

# extract_tgz <archive_path_or_name> <target_dir> [signature_file]
# A valid detached GPG signature is mandatory (default: <archive>.sig),
# verified with gpgv against a root-owned keyring of trusted keys only.
# Flow: verify signature -> validate members -> extract into quarantine ->
# malware scan -> move into target_dir.
extract_tgz () {
    if [[ $# -lt 2 || $# -gt 3 ]]; then
        echo "Usage: extract_tgz <archive_path_or_name> <target_dir> [signature_file]" >&2
        return 2
    fi

    local src="$1"
    local dest_dir="$2"
    local sig="${3:-}"
    local quarantine rc=0

    # If caller gave a bare name, assume it lives in /tmp
    if [[ "$src" != */* ]]; then
        src="/tmp/${src}"
    fi
    [[ -z "$sig" ]] && sig="${src}.sig"

    if [[ ! -f "$src" || -L "$src" ]]; then
        echo "Archive not found or not a regular file: $src" >&2
        return 1
    fi

    if [[ ! -d "$dest_dir" ]]; then
        echo "Target directory does not exist: $dest_dir" >&2
        return 1
    fi

    # 1. Authenticity + integrity: detached GPG signature from a trusted key.
    if [[ ! -f "$sig" ]]; then
        echo "Signature file not found: $sig" >&2
        return 1
    fi
    if ! command -v gpgv >/dev/null 2>&1; then
        echo "gpgv is required but not installed" >&2
        return 1
    fi
    local owner mode
    if [[ ! -f "$trustedKeyring" ]]; then
        echo "Trusted keyring not found: $trustedKeyring" >&2
        return 1
    fi
    read -r owner mode < <(stat --format='%u %a' "$trustedKeyring")
    if [[ "$owner" != "0" ]] || (( (8#$mode & 0022) != 0 )); then
        echo "Trusted keyring must be root-owned and not group/world-writable: $trustedKeyring" >&2
        return 1
    fi
    if ! gpgv --keyring "$trustedKeyring" -- "$sig" "$src"; then
        echo "GPG signature verification failed for $src" >&2
        return 1
    fi

    # 2. Structure: reject unsafe member paths and types before extracting.
    _tgz_check_members "$src" || return 1

    # 3. Malware scanning is mandatory; fail closed if no scanner exists.
    if ! command -v clamscan >/dev/null 2>&1; then
        echo "clamscan (ClamAV) is required but not installed" >&2
        return 1
    fi

    # 4. Extract into a private quarantine directory.
    local qowner qmode
    if [[ ! -d "$quarantineRoot" || -L "$quarantineRoot" ]]; then
        echo "Quarantine root missing (create it with create_quarantine_root): $quarantineRoot" >&2
        return 1
    fi
    read -r qowner qmode < <(stat --format='%u %a' "$quarantineRoot")
    if [[ "$qowner" != "0" || "$qmode" != "700" ]]; then
        echo "Quarantine root must be root-owned with mode 700: $quarantineRoot" >&2
        return 1
    fi
    quarantine="$(mktemp -d "${quarantineRoot}/extract.XXXXXX")" || return 1
    chmod 700 "$quarantine"

    if ! tar -xzf "$src" -C "$quarantine" --no-same-owner --no-same-permissions; then
        echo "tar failed for $src" >&2
        rc=1
    fi

    # 5. Scan the extracted files (exit 1 = infected, 2 = error).
    if [[ $rc -eq 0 ]]; then
        if ! clamscan --recursive --infected --no-summary "$quarantine"; then
            echo "Malware scan failed or found infections in $src" >&2
            rc=1
        fi
    fi

    # 6. Only a clean tree leaves quarantine.
    if [[ $rc -eq 0 ]]; then
        if ! cp -a --no-preserve=ownership "${quarantine}/." "$dest_dir/"; then
            echo "Failed to move files into $dest_dir" >&2
            rc=1
        fi
    fi

    rm -rf -- "$quarantine"
    [[ $rc -eq 0 ]] && echo "$src verified, scanned and extracted into $dest_dir"
    return $rc
}
