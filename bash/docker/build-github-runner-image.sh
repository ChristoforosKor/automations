#!/usr/bin/env bash
set -Eeuo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
image="${GITHUB_RUNNER_IMAGE:-automations/github-runner:2.339.1}"

docker build \
    --build-arg RUNNER_VERSION=2.339.1 \
    --build-arg RUNNER_SHA256=e281e58381a03c67a5f4387b0323ac57c879e24872a46e14570b1ef0690f49d0 \
    --tag "$image" \
    "${script_dir}/../../docker/runners/github"
