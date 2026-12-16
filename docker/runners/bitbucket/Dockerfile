FROM ubuntu:24.04

ARG RUNNER_VERSION
ARG RUNNER_SHA256

ENV DEBIAN_FRONTEND=noninteractive
RUN test -n "$RUNNER_VERSION" && test -n "$RUNNER_SHA256" \
    && apt-get update \
    && apt-get install --yes --no-install-recommends ca-certificates curl openjdk-17-jre-headless tar \
    && mkdir -p /opt/bitbucket-runner \
    && curl --fail --location --retry 3 \
        "https://product-downloads.atlassian.com/software/bitbucket/pipelines/atlassian-bitbucket-pipelines-runner-${RUNNER_VERSION}.tar.gz" \
        --output /tmp/bitbucket-runner.tar.gz \
    && echo "${RUNNER_SHA256}  /tmp/bitbucket-runner.tar.gz" | sha256sum --check --status \
    && tar -xzf /tmp/bitbucket-runner.tar.gz -C /opt/bitbucket-runner \
    && rm -f /tmp/bitbucket-runner.tar.gz \
    && rm -rf /var/lib/apt/lists/*

COPY entrypoint.sh /usr/local/bin/bitbucket-runner-entrypoint
RUN chmod 0755 /usr/local/bin/bitbucket-runner-entrypoint

ENTRYPOINT ["/usr/local/bin/bitbucket-runner-entrypoint"]
