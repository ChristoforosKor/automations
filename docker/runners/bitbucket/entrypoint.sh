#!/usr/bin/env bash
set -Eeuo pipefail

: "${RUNNER_STATE_DIR:=/runner-state}"
: "${BITBUCKET_WORKSPACE_UUID:?BITBUCKET_WORKSPACE_UUID is required}"
: "${BITBUCKET_RUNNER_UUID:?BITBUCKET_RUNNER_UUID is required}"
: "${BITBUCKET_OAUTH_CLIENT_ID:?BITBUCKET_OAUTH_CLIENT_ID is required}"
: "${BITBUCKET_OAUTH_CLIENT_SECRET:?BITBUCKET_OAUTH_CLIENT_SECRET is required}"
: "${BITBUCKET_RUNNER_NAME:?BITBUCKET_RUNNER_NAME is required}"

runner_home="${RUNNER_STATE_DIR}/runtime"
mkdir -p "$runner_home"
cp -R /opt/bitbucket-runner/. "$runner_home/"

mkdir -p "${RUNNER_STATE_DIR}/work"
runner_args=(
    --accountUuid "$BITBUCKET_WORKSPACE_UUID"
    --runnerUuid "$BITBUCKET_RUNNER_UUID"
    --OAuthClientId "$BITBUCKET_OAUTH_CLIENT_ID"
    --OAuthClientSecret "$BITBUCKET_OAUTH_CLIENT_SECRET"
    --workingDirectory "${RUNNER_STATE_DIR}/work"
    --runtime linux-shell
    --name "$BITBUCKET_RUNNER_NAME"
)
if [[ -n "${BITBUCKET_REPOSITORY_UUID:-}" ]]; then
    runner_args+=(--repositoryUuid "$BITBUCKET_REPOSITORY_UUID")
fi

exec "${runner_home}/bin/start.sh" "${runner_args[@]}"
