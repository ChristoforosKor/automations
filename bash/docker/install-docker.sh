#!/usr/bin/env bash
set -Eeuo pipefail

if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
    if [[ "${EUID}" -eq 0 ]] && command -v systemctl >/dev/null 2>&1 && systemctl cat docker.service >/dev/null 2>&1; then
        systemctl enable docker
    fi
    echo "Docker daemon is already available"
    exit 0
fi

if [[ "${EUID}" -ne 0 ]]; then
    echo "Run Docker setup as root (for example, through sudo bash bash/site.sh)" >&2
    exit 1
fi

if [[ ! -r /etc/os-release ]]; then
    echo "Cannot identify the operating system from /etc/os-release" >&2
    exit 1
fi

# shellcheck disable=SC1091
. /etc/os-release
case "${ID:-}" in
    debian|ubuntu) ;;
    *)
        echo "Automatic Docker installation supports Ubuntu and Debian only (found '${ID:-unknown}')" >&2
        exit 1
        ;;
esac

docker_service_available=0
if command -v systemctl >/dev/null 2>&1 && systemctl cat docker.service >/dev/null 2>&1; then
    docker_service_available=1
elif [[ -x /etc/init.d/docker ]]; then
    docker_service_available=1
fi

if ! command -v docker >/dev/null 2>&1 || [[ "$docker_service_available" -ne 1 ]]; then
    if ! command -v apt-get >/dev/null 2>&1; then
        echo "apt-get is required to install Docker on this operating system" >&2
        exit 1
    fi
    apt-get update
    DEBIAN_FRONTEND=noninteractive apt-get install --yes docker.io
fi

if command -v systemctl >/dev/null 2>&1; then
    systemctl enable --now docker
elif command -v service >/dev/null 2>&1; then
    service docker start
else
    echo "Neither systemctl nor service is available to start the Docker daemon" >&2
    exit 1
fi

for attempt in {1..30}; do
    if docker info >/dev/null 2>&1; then
        echo "Docker daemon is ready"
        exit 0
    fi
    sleep 1
done

echo "Docker daemon did not become available after startup" >&2
if command -v systemctl >/dev/null 2>&1; then
    systemctl --no-pager --full status docker.service || true
    if command -v journalctl >/dev/null 2>&1; then
        journalctl --no-pager -u docker.service -n 50 || true
    fi
elif command -v service >/dev/null 2>&1; then
    service docker status || true
fi
docker info
exit 1
