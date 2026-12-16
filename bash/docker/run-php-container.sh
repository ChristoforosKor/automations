#!/usr/bin/env bash
set -Eeuo pipefail

usage() {
    echo "Usage: $0 <container-name> <web-root> <app-uid> <app-gid> <site-gid> <network>" >&2
}

if [[ $# -ne 6 ]]; then
    usage
    exit 2
fi

container_name="$1"
web_root="$2"
app_uid="$3"
app_gid="$4"
site_gid="$5"
network="$6"

if [[ ! "$container_name" =~ ^[a-zA-Z0-9][a-zA-Z0-9_.-]*$ || ! "$network" =~ ^[a-zA-Z0-9][a-zA-Z0-9_.-]*$ ]]; then
    echo "Container and network names may contain only letters, digits, '.', '_' and '-'" >&2
    exit 2
fi
if [[ ! -d "$web_root" || "$web_root" != /* ]]; then
    echo "Web root must be an existing absolute directory: $web_root" >&2
    exit 2
fi
for id in "$app_uid" "$app_gid" "$site_gid"; do
    if [[ ! "$id" =~ ^[1-9][0-9]*$ ]]; then
        echo "Container UID and GIDs must be positive numeric IDs" >&2
        exit 2
    fi
done

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=docker-config.sh
. "${script_dir}/docker-config.sh"

if ! command -v docker >/dev/null 2>&1 || ! docker info >/dev/null 2>&1; then
    echo "Docker daemon is unavailable; run install-docker.sh first" >&2
    exit 1
fi
if ! docker image inspect "$DOCKER_IMAGE" >/dev/null 2>&1; then
    echo "Required image is missing: $DOCKER_IMAGE (run build-php-image.sh first)" >&2
    exit 1
fi

if ! docker network inspect "$network" >/dev/null 2>&1; then
    docker network create "$network" >/dev/null
fi

if docker container inspect "$container_name" >/dev/null 2>&1; then
    managed="$(docker inspect --format '{{ index .Config.Labels "com.christoforoskor.automations.managed" }}' "$container_name")"
    if [[ "$managed" != "true" ]]; then
        echo "Refusing to replace unmanaged container: $container_name" >&2
        exit 1
    fi
    docker container rm --force "$container_name" >/dev/null
fi

docker run --detach \
    --name "$container_name" \
    --label com.christoforoskor.automations.managed=true \
    --user "${app_uid}:${app_gid}" \
    --group-add "$site_gid" \
    --read-only \
    --tmpfs /run:rw,noexec,nosuid,size=16m \
    --tmpfs /tmp:rw,noexec,nosuid,size=64m \
    --cap-drop ALL \
    --security-opt no-new-privileges:true \
    --pids-limit 128 \
    --mount "type=bind,src=${web_root},dst=/var/www/html,rw" \
    --network "$network" \
    --restart unless-stopped \
    "$DOCKER_IMAGE"
