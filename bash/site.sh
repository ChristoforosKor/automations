#!/bin/bash

scriptDir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
libsDir="${scriptDir}/libs"
source "${libsDir}/dir-make.sh"
source "${libsDir}/user-make.sh"
source "${libsDir}/extract-tgz.sh"
source "${libsDir}/permissions-set.sh"


# ---- Step 1: Check input ----
domain=$1
skipExistingUser="${2:-0}"
skipExistingDirectory="${3:-0}"
tgzBackup="${4:-}"
tgzSig="${5:-}"

if [ -z "$domain" ]; then
    echo "Usage: $0 sitename [skipExistingUser] [skipExistingDirectory] [tgzBackup] [tgzSignature]"
    exit 1
fi

case "$skipExistingUser" in
    0|1) ;;
    *) echo "skipExistingUser must be 0 or 1 (got '$skipExistingUser')" >&2; exit 1 ;;
esac
case "$skipExistingDirectory" in
    0|1) ;;
    *) echo "skipExistingDirectory must be 0 or 1 (got '$skipExistingDirectory')" >&2; exit 1 ;;
esac


if [ -n "$tgzBackup" ]; then
    tgzResolved="$tgzBackup"
    [[ "$tgzResolved" != */* ]] && tgzResolved="/tmp/${tgzResolved}"
    if [ ! -f "${tgzSig:-${tgzResolved}.sig}" ]; then
        echo "Signature file not found: ${tgzSig:-${tgzResolved}.sig} (a detached GPG signature is required)" >&2
        exit 1
    fi
fi

noTLD="${domain%.*}"
normName="${noTLD//./_}"
normName="${normName//[^a-zA-Z0-9_]/}"

if [ -z "$normName" ]; then
	echo "Domain '$domain' produced an empty normalized name after sanitization" >&2
	echo "Use a domain containing at least one alphanumeric character" >&2
	exit 1
fi

appUser="${normName}_app"
siteUser="${normName}_site"
deployUser="${normName}_deploy"
toCreateUsers=("$appUser" "$siteUser" "$deployUser")

# ---- Step 2: Create users ----
users=()
for user in "${toCreateUsers[@]}"; do
    if ! name=$(create_user "$user" "$skipExistingUser"); then
        echo "Failed to create user: $user" >&2
        exit 1
    fi
    users+=("$name")
done
echo "Created user: ${users[*]}"

# ---- Step 3: Group membership (app user joins the site group) ----
if ! usermod --append --groups "$siteUser" "$appUser"; then
    echo "Failed to add $appUser to supplementary group $siteUser" >&2
    exit 1
fi

# ---- Step 4a: Create directories ----
if ! newDir=$(create_directory "$normName" "$skipExistingDirectory"); then
    echo "Failed to create directory: $normName" >&2
    exit 1
fi
if [ -z "$newDir" ] || [ ! -d "$newDir" ]; then
    echo "create_directory returned invalid path: '$newDir'" >&2
    exit 1
fi

if ! newWebDir=$(create_directory "${normName}/web" "$skipExistingDirectory"); then
    echo "Failed to create web directory: ${newDir}/web" >&2
    exit 1
fi
if [ -z "$newWebDir" ] || [ ! -d "$newWebDir" ]; then
    echo "create_directory returned invalid web path: '$newWebDir'" >&2
    exit 1
fi
echo "Created directory: $newDir"

if ! quarantineDir=$(create_quarantine_root); then
    echo "Failed to create quarantine directory" >&2
    exit 1
fi

# ---- Step 4b: Old site files (extract backup, only if provided) ----

if [ -n "$tgzBackup" ]; then
    echo "Start extraction $tgzBackup"
    if ! extract_tgz "$tgzBackup" "$newWebDir" "$tgzSig"; then
        echo "Extraction failed: $tgzBackup -> $newWebDir" >&2
        exit 1
    fi
    echo "Extraction OK"
fi

# ---- Step 5: Joomla writable directories ----
for relativePath in images cache administrator/cache logs; do
    if ! mkdir -p "${newWebDir}/${relativePath}"; then
        echo "Failed to create Joomla directory: ${newWebDir}/${relativePath}" >&2
        exit 1
    fi
done

# ---- Step 6: Permissions ----
echo "Setting permissions"
if ! set_site_permissions "$newDir" "$newWebDir" "$deployUser" "$siteUser" "$appUser"; then
    echo "Failed to set permissions for $newDir" >&2
    exit 1
fi

# Further steps (Docker, PHP-FPM container, CI runners) are not part of
# this flow yet. Their scripts remain in bash/docker/ and bash/runners/.
