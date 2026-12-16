#!/usr/bin/env bash
set -Eeuo pipefail

if [[ $# -ne 2 ]]; then
    echo "Usage: $0 <runner-version> <runner-sha256>" >&2
    exit 2
fi

runner_version="$1"
runner_sha256="$2"
if [[ ! "$runner_version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "Bitbucket runner version must use numeric major.minor.patch format" >&2
    exit 2
fi
if [[ ! "$runner_sha256" =~ ^[[:xdigit:]]{64}$ ]]; then
    echo "Bitbucket runner SHA-256 must contain exactly 64 hexadecimal characters" >&2
    exit 2
fi

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
image="${BITBUCKET_RUNNER_IMAGE:-automations/bitbucket-runner:${runner_version}}"

docker build \
    --build-arg "RUNNER_VERSION=${runner_version}" \
    --build-arg "RUNNER_SHA256=${runner_sha256}" \
    --tag "$image" \
    "${script_dir}/../../docker/runners/bitbucket"
