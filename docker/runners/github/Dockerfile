FROM ubuntu:24.04

ARG RUNNER_VERSION
ARG RUNNER_SHA256

ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update \
    && apt-get install --yes --no-install-recommends ca-certificates curl git \
    && rm -rf /var/lib/apt/lists/*

RUN test -n "$RUNNER_VERSION" && test -n "$RUNNER_SHA256" \
    && mkdir -p /opt/actions-runner \
    && curl --fail --location --retry 3 \
        "https://github.com/actions/runner/releases/download/v${RUNNER_VERSION}/actions-runner-linux-x64-${RUNNER_VERSION}.tar.gz" \
        --output /tmp/actions-runner.tar.gz \
    && echo "${RUNNER_SHA256}  /tmp/actions-runner.tar.gz" | sha256sum --check --status \
    && tar -xzf /tmp/actions-runner.tar.gz -C /opt/actions-runner \
    && /opt/actions-runner/bin/installdependencies.sh \
    && rm -f /tmp/actions-runner.tar.gz \
    && rm -rf /var/lib/apt/lists/*

COPY entrypoint.sh /usr/local/bin/github-runner-entrypoint
RUN chmod 0755 /usr/local/bin/github-runner-entrypoint

ENTRYPOINT ["/usr/local/bin/github-runner-entrypoint"]
