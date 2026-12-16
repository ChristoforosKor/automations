#!/usr/bin/env bash
set -Eeuo pipefail

: "${RUNNER_STATE_DIR:=/runner-state}"
: "${GITHUB_REPOSITORY_URL:?GITHUB_REPOSITORY_URL is required}"
: "${GITHUB_RUNNER_NAME:?GITHUB_RUNNER_NAME is required}"
: "${GITHUB_RUNNER_LABELS:=self-hosted,linux,x64}"

mkdir -p "$RUNNER_STATE_DIR"
cd "$RUNNER_STATE_DIR"
cp -R /opt/actions-runner/. "$RUNNER_STATE_DIR/"

if [[ ! -f .runner ]]; then
    : "${GITHUB_RUNNER_TOKEN:?GITHUB_RUNNER_TOKEN is required for initial registration}"
    ./config.sh \
        --unattended \
        --url "$GITHUB_REPOSITORY_URL" \
        --token "$GITHUB_RUNNER_TOKEN" \
        --name "$GITHUB_RUNNER_NAME" \
        --labels "$GITHUB_RUNNER_LABELS" \
        --work "${RUNNER_STATE_DIR}/_work" \
        --disableupdate
fi

exec ./run.sh
