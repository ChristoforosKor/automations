#!/usr/bin/env bash
set -Eeuo pipefail

usage() {
    echo "Usage: $0 <app-name> <app-root> <runner-uid> <runner-gid> <config-directory>" >&2
}

if [[ $# -ne 5 ]]; then
    usage
    exit 2
fi

app_name="$1"
app_root="$2"
runner_uid="$3"
runner_gid="$4"
config_dir="$5"

if [[ ! "$app_name" =~ ^[a-zA-Z0-9][a-zA-Z0-9_-]*$ ]]; then
    echo "Application name may contain only letters, digits, '_' and '-'" >&2
    exit 2
fi
if [[ ! -d "$app_root" || "$app_root" != /* || "$app_root" == *,* ]]; then
    echo "Application root must be an existing absolute directory without commas: $app_root" >&2
    exit 2
fi
for id in "$runner_uid" "$runner_gid"; do
    if [[ ! "$id" =~ ^[1-9][0-9]*$ ]]; then
        echo "Runner UID and GID must be positive numeric IDs" >&2
        exit 2
    fi
done
if [[ ! -d "$config_dir" || ! -r "${config_dir}/app.conf" ]]; then
    echo "Runner application config is missing or unreadable: ${config_dir}/app.conf" >&2
    exit 2
fi

check_trusted_config() {
    local path="$1"
    local owner mode
    read -r owner mode < <(stat --format='%u %a' "$path")
    if [[ "$owner" != "0" ]] || (( (8#$mode & 0022) != 0 )); then
        echo "Runner config must be root-owned and not group/world-writable: $path" >&2
        return 1
    fi
}

check_trusted_config "$config_dir"
check_trusted_config "${config_dir}/app.conf"

# These configuration files are trusted root-managed shell assignments.
# shellcheck disable=SC1090
source "${config_dir}/app.conf"
: "${RUNNER_STATE_ROOT:?RUNNER_STATE_ROOT must be set in app.conf}"
if [[ "$RUNNER_STATE_ROOT" != /* || "$RUNNER_STATE_ROOT" == "/" || "$RUNNER_STATE_ROOT" == *,* ]]; then
    echo "RUNNER_STATE_ROOT must be an absolute non-root path without commas" >&2
    exit 2
fi
state_root="${RUNNER_STATE_ROOT%/}"
app_root_normalized="${app_root%/}"
if [[ "$state_root/" == "$app_root_normalized/"* || "$app_root_normalized/" == "$state_root/"* ]]; then
    echo "Runner state root and application root must not contain one another" >&2
    exit 2
fi

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
docker_dir="$(cd -- "${script_dir}/../docker" && pwd)"
started=0

for provider in github bitbucket; do
    provider_config="${config_dir}/${provider}.conf"
    container_name="${app_name}_${provider}_runner"
    if [[ ! -f "$provider_config" ]]; then
        if docker container inspect "$container_name" >/dev/null 2>&1; then
            managed="$(docker inspect --format '{{ index .Config.Labels "com.christoforoskor.automations.managed" }}' "$container_name")"
            if [[ "$managed" != "true" ]]; then
                echo "Refusing to remove unmanaged container: $container_name" >&2
                exit 1
            fi
            docker container rm --force "$container_name" >/dev/null
            echo "Removed disabled ${provider} runner: ${container_name}"
        fi
        continue
    fi

    check_trusted_config "$provider_config"
    # shellcheck disable=SC1090
    source "$provider_config"

    state_dir="${RUNNER_STATE_ROOT}/${app_name}/${provider}"
    case "$provider" in
        github)
            : "${GITHUB_REPOSITORY_URL:?GITHUB_REPOSITORY_URL must be set in github.conf}"
            if [[ ! "$GITHUB_REPOSITORY_URL" =~ ^https://github\.com/[A-Za-z0-9._-]+/[A-Za-z0-9._-]+/?$ ]]; then
                echo "GITHUB_REPOSITORY_URL must identify a github.com repository" >&2
                exit 2
            fi
            : "${GITHUB_RUNNER_NAME:=${app_name}-github}"
            : "${GITHUB_RUNNER_LABELS:=self-hosted,linux,x64}"
            if [[ ! -f "${state_dir}/.runner" && -z "${GITHUB_RUNNER_TOKEN:-}" ]]; then
                echo "GITHUB_RUNNER_TOKEN must be supplied in the environment for initial registration" >&2
                exit 2
            fi
            : "${GITHUB_RUNNER_IMAGE:=automations/github-runner:2.339.1}"
            export GITHUB_RUNNER_IMAGE
            bash "${docker_dir}/build-github-runner-image.sh"
            runner_image="$GITHUB_RUNNER_IMAGE"
            ;;
        bitbucket)
            : "${BITBUCKET_WORKSPACE_UUID:?BITBUCKET_WORKSPACE_UUID must be set in bitbucket.conf}"
            : "${BITBUCKET_REPOSITORY_UUID:?BITBUCKET_REPOSITORY_UUID must be set in bitbucket.conf}"
            : "${BITBUCKET_RUNNER_UUID:?BITBUCKET_RUNNER_UUID must be set in bitbucket.conf}"
            : "${BITBUCKET_OAUTH_CLIENT_ID:?BITBUCKET_OAUTH_CLIENT_ID must be supplied in the environment}"
            : "${BITBUCKET_OAUTH_CLIENT_SECRET:?BITBUCKET_OAUTH_CLIENT_SECRET must be supplied in the environment}"
            : "${BITBUCKET_RUNNER_VERSION:?BITBUCKET_RUNNER_VERSION must be set in bitbucket.conf}"
            : "${BITBUCKET_RUNNER_SHA256:?BITBUCKET_RUNNER_SHA256 must be set in bitbucket.conf}"
            : "${BITBUCKET_RUNNER_NAME:=${app_name}-bitbucket}"
            : "${BITBUCKET_RUNNER_IMAGE:=automations/bitbucket-runner:${BITBUCKET_RUNNER_VERSION}}"
            export BITBUCKET_RUNNER_IMAGE
            bash "${docker_dir}/build-bitbucket-runner-image.sh" \
                "$BITBUCKET_RUNNER_VERSION" "$BITBUCKET_RUNNER_SHA256"
            runner_image="$BITBUCKET_RUNNER_IMAGE"
            ;;
    esac

    install -d --owner=0 --group=0 --mode=0755 "$RUNNER_STATE_ROOT" "${RUNNER_STATE_ROOT}/${app_name}"
    install -d --owner="$runner_uid" --group="$runner_gid" --mode=0700 "$state_dir"

    if docker container inspect "$container_name" >/dev/null 2>&1; then
        managed="$(docker inspect --format '{{ index .Config.Labels "com.christoforoskor.automations.managed" }}' "$container_name")"
        if [[ "$managed" != "true" ]]; then
            echo "Refusing to replace unmanaged container: $container_name" >&2
            exit 1
        fi
        docker container rm --force "$container_name" >/dev/null
    fi

    docker_args=(
        run --detach
        --name "$container_name"
        --label com.christoforoskor.automations.managed=true
        --label "com.christoforoskor.automations.runner-provider=${provider}"
        --user "${runner_uid}:${runner_gid}"
        --read-only
        --tmpfs /tmp:rw,nosuid,size=256m
        --cap-drop ALL
        --security-opt no-new-privileges:true
        --pids-limit 512
        --mount "type=bind,src=${app_root},dst=/deployment,rw"
        --mount "type=bind,src=${state_dir},dst=/runner-state,rw"
        --env "APP_NAME=${app_name}"
        --env APP_ROOT=/deployment
        --env RUNNER_STATE_DIR=/runner-state
        --env HOME=/tmp
        --restart unless-stopped
    )

    case "$provider" in
        github)
            docker_args+=(
                --env "GITHUB_REPOSITORY_URL=${GITHUB_REPOSITORY_URL}"
                --env "GITHUB_RUNNER_NAME=${GITHUB_RUNNER_NAME}"
                --env "GITHUB_RUNNER_LABELS=${GITHUB_RUNNER_LABELS}"
            )
            if [[ ! -f "${state_dir}/.runner" ]]; then
                docker_args+=(--env GITHUB_RUNNER_TOKEN)
            fi
            ;;
        bitbucket)
            docker_args+=(
                --env "BITBUCKET_WORKSPACE_UUID=${BITBUCKET_WORKSPACE_UUID}"
                --env "BITBUCKET_REPOSITORY_UUID=${BITBUCKET_REPOSITORY_UUID}"
                --env "BITBUCKET_RUNNER_UUID=${BITBUCKET_RUNNER_UUID}"
                --env "BITBUCKET_RUNNER_NAME=${BITBUCKET_RUNNER_NAME}"
                --env BITBUCKET_OAUTH_CLIENT_ID
                --env BITBUCKET_OAUTH_CLIENT_SECRET
            )
            ;;
    esac

    if ! docker image inspect "$runner_image" >/dev/null 2>&1; then
        echo "Runner image is unavailable after build: $runner_image" >&2
        exit 1
    fi
    docker "${docker_args[@]}" "$runner_image" >/dev/null
    echo "Started ${provider} runner: ${container_name}"
    started=1
done

if [[ "$started" -eq 0 ]]; then
    echo "No provider runner configs found in $config_dir"
fi
