#!/bin/bash

scriptDir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
libsDir="${scriptDir}/libs"
dockerDir="${scriptDir}/docker"
runnerDir="${scriptDir}/runners"
source "${libsDir}/dir-make.sh"
source "${libsDir}/user-make.sh"
source "${libsDir}/extract-tgz.sh"
source "${libsDir}/permissions-set.sh"


# ---- Prepare variables (with defaults + validation) ----
domain=$1
skipExistingUser="${2:-0}"
skipExistingDirectory="${3:-0}"
tgzBackup="${4:-}"

if [ -z "$domain" ]; then
    echo "Usage: $0 sitename [skipExistingUser] [skipExistingDirectory] [tgzBackup]"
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

# ---- Ensure the shared PHP-FPM image is available ----
if ! bash "${dockerDir}/install-docker.sh"; then
    echo "Failed to install or start Docker" >&2
    exit 1
fi
if ! bash "${dockerDir}/build-php-image.sh"; then
    echo "Failed to build the Joomla PHP-FPM image" >&2
    exit 1
fi

# ---- Create users ----
users=()
for user in "${toCreateUsers[@]}"; do
    if ! name=$(create_user "$user" "$skipExistingUser"); then
        echo "Failed to create user: $user" >&2
        exit 1
    fi
    users+=("$name")
done
echo "Created user: ${users[*]}"

# ---- Allow PHP-FPM to read the nginx-readable Joomla tree ----
if ! usermod --append --groups "$siteUser" "$appUser"; then
    echo "Failed to add $appUser to supplementary group $siteUser" >&2
    exit 1
fi

# ---- Create directories (with hard failure checks) ----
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

# ---- Extract backup (only if provided) ----

if [ -n "$tgzBackup" ]; then
    echo "Start extraction $tgzBackup"
    if ! extract_tgz "$tgzBackup" "$newWebDir"; then
        echo "Extraction failed: $tgzBackup -> $newWebDir" >&2
        exit 1
    fi
    echo "Extraction OK"
fi

# ---- Ensure Joomla writable directories exist in their original locations ----
for relativePath in images cache administrator/cache logs; do
    if ! mkdir -p "${newWebDir}/${relativePath}"; then
        echo "Failed to create Joomla directory: ${newWebDir}/${relativePath}" >&2
        exit 1
    fi
done

# ---- Permissions ----
echo "Setting permissions"
if ! set_site_permissions "$newDir" "$newWebDir" "$deployUser" "$siteUser" "$appUser"; then
    echo "Failed to set permissions for $newDir" >&2
    exit 1
fi

# ---- Start this site's isolated PHP-FPM container ----
appUid="$(id -u "$appUser")" || { echo "Failed to read UID for $appUser" >&2; exit 1; }
appGid="$(id -g "$appUser")" || { echo "Failed to read GID for $appUser" >&2; exit 1; }
siteGid="$(id -g "$siteUser")" || { echo "Failed to read GID for $siteUser" >&2; exit 1; }
if ! bash "${dockerDir}/run-php-container.sh" \
    "${normName}_php74" "$newWebDir" "$appUid" "$appGid" "$siteGid" "${normName}_private"; then
    echo "Failed to start PHP-FPM container for $normName" >&2
    exit 1
fi

# ---- Start configured self-hosted runners, if present ----
runnerConfigDir="${RUNNER_CONFIG_ROOT:-/etc/automations/runners}/${normName}"
if [[ -f "${runnerConfigDir}/app.conf" ]]; then
    deployUid="$(id -u "$deployUser")" || { echo "Failed to read UID for $deployUser" >&2; exit 1; }
    deployGid="$(id -g "$deployUser")" || { echo "Failed to read GID for $deployUser" >&2; exit 1; }
    if ! bash "${runnerDir}/run-configured.sh" \
        "$normName" "$newWebDir" "$deployUid" "$deployGid" "$runnerConfigDir"; then
        echo "Failed to start configured runners for $normName" >&2
        exit 1
    fi
fi

