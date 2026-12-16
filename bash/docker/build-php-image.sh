#!/usr/bin/env bash
set -Eeuo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=docker-config.sh
. "${script_dir}/docker-config.sh"
dockerfile_dir="$(cd -- "${script_dir}/../../docker/php74" && pwd)"

if ! command -v docker >/dev/null 2>&1 || ! docker info >/dev/null 2>&1; then
    echo "Docker daemon is unavailable; run install-docker.sh first" >&2
    exit 1
fi

docker build --tag "$DOCKER_IMAGE" "$dockerfile_dir"
