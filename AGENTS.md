# Repository guide for coding agents

This file is the canonical repository-wide guide for automated and human
contributors. Read it before changing code. Tool-specific instruction files
must point here instead of maintaining duplicate guidance.

## Project purpose

This repository contains Bash scripts for provisioning per-site Linux accounts,
directories, ownership, permissions, Joomla writable-directory ACLs, and
per-site PHP-FPM containers. The intended deployment architecture and security
decisions are documented in
[`docs/architecture.md`](docs/architecture.md). Script usage and operational
requirements are in [`docs/operations.md`](docs/operations.md).

## Working rules

- Keep changes focused and preserve existing shell conventions.
- Treat the architecture document as the canonical record of accepted design
  decisions. Update it when implementation or decisions change.
- Do not infer implemented infrastructure from design notes: this repository
  has PHP-FPM image build and container lifecycle scripts, but no Docker Compose
  files, nginx configuration, database provisioning, or CI deployment workflow.
- Treat site provisioning and permission changes as privileged operations.
  Never run `bash/tests/reset.sh` casually: it deletes `/srv/test` and calls
  `userdel` for test accounts.
- Only use trusted backup archives. The extractor requires a valid detached GPG
  signature, validates archive members, and scans the quarantined files with
  ClamAV before copying them into the web root. Do not bypass or weaken these
  checks; a clean scan does not make an archive trustworthy.
- Joomla 3.10 and PHP 7.4 are legacy, unsupported versions. Do not describe the
  planned deployment as safely supported for public production use.
- Do not add a writable directory or grant PHP-FPM broader write access unless
  the architecture is explicitly revised.
- Do not commit credentials, private keys, live site data, or backup archives.

## Validation

For Bash changes, run syntax checks on changed scripts, for example:

```sh
bash -n bash/site.sh bash/libs/permissions-set.sh
git diff --check
```

The repository does not currently have an automated test framework. Do not run
the destructive reset script as a substitute for tests. For permission-helper
changes, prefer isolated temporary-directory tests with mocked privileged
commands; do not modify real `/srv` site data.

## Repository map

- `bash/site.sh`: site account and directory provisioning entry point.
- `bash/create_user.sh`: standalone, privileged setup of the `ansible`
  administration account (SSH key and passwordless sudo). Not called by
  `site.sh`.
- `bash/libs/`: sourced helpers for account creation, directory creation,
  SSH directory setup, archive extraction, and ownership/permissions/ACL setup.
- `bash/libs/ssh-keys-add.sh`: `add_ssh_keys` helper, sourced or run directly.
  Use it whenever a script needs to add SSH public keys. It requires an existing
  `authorized_keys` file; `ssh-dir-make.sh` creates one.
- `bash/libs/install-claude-cli.sh`: standalone (not sourced) installer for the
  Claude Code CLI on a VM; not part of site provisioning.
- `bash/docker/`: Docker daemon, shared PHP image, and per-site container
  scripts. Not currently called by `site.sh`.
- `bash/runners/`: self-hosted runner startup. Not currently called by
  `site.sh`.
- `docker/php74/`: PHP 7.4-FPM image definition and Joomla PHP configuration.
- `bash/tests/reset.sh`: destructive manual cleanup helper, not a safe test
  runner.
- `docs/architecture.md`: canonical intended design and security boundaries.
- `docs/operations.md`: current script behavior, invocation, and host
  prerequisites.
- `bash/docs/analisys.txt`: legacy path retained as a pointer to the canonical
  documentation.
