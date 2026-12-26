# Architecture and security decisions

This document is the canonical description of the intended site-hosting
architecture. It records decisions, not a claim that every component is
implemented in this repository.

## Purpose and topology

- Host multiple legacy Joomla sites, with one internal nginx container and one
  PHP-FPM container per site.
- A host reverse proxy terminates TLS and routes domains to each site's
  internal nginx listener.
- Each site has its own private Docker network and PHP-FPM container; a
  separate project hosts the shared MariaDB container. The reusable PHP-FPM
  image is shared across sites.
- Each site gets its own database and database user, with that user granted
  access only to its own database.
- Site nginx ports bind to loopback only. The reverse proxy is the public
  entry point.
- The shared database container joins each site's private external network;
  other site containers do not join one another's networks.

## Service identities

The provisioning script derives a site prefix from the supplied domain and
creates these system users, each with a same-name primary group:

- `<site>_app`: PHP-FPM process user.
- `<site>_site`: nginx process user and group used for read access to the
  Joomla tree.
- `<site>_deploy`: provider-neutral self-hosted runner/deployment user.

Host-assigned numeric IDs must match the corresponding container process IDs
for bind-mount permission checks. The script adds `<site>_app` to the
supplementary `<site>_site` group. Docker does not automatically pass host
supplementary group membership into a container, so the PHP-FPM service must
also configure `group_add` with the numeric GID of `<site>_site`.

Separately from the per-site identities, `bash/create_user.sh` creates a
host-wide `ansible` administration account. It has a login shell, public-key
SSH access, and passwordless sudo for all commands, so its private key is
equivalent to root access on the host. It must not be used as a site, deploy,
or runner identity.

## Joomla files and permissions

The Joomla directory tree stays in its original layout under
`/srv/<site>/web`; writable paths are not relocated to a separate data tree.

- `/srv/<site>` is owned by `<site>_deploy:root`, mode `0700`.
- `/srv/<site>/web` is recursively owned by
  `<site>_deploy:<site>_site`.
- Directories under `web` have mode `2750`; files have mode `0640`. Setgid on
  directories causes new entries to inherit the nginx-readable group.
- PHP-FPM can read the application tree through its supplementary site group.
- The app user gets write access only to `images`, `cache`,
  `administrator/cache`, and `logs`.
- POSIX ACLs grant the app user `rwx` on `images`; under `cache`,
  `administrator/cache`, and `logs`, they grant `rwx` on directories and `rw`
  on files, with default ACLs on directories for newly created content.
- nginx mounts the Joomla tree read-only. PHP-FPM mounts it read-write, but
  host ownership, modes, and ACLs restrict its write access.
- The host needs ACL support and the `setfacl` utility.

The deploy process uses explicit modes, such as
`rsync -rlt --chmod=D2750,F640`, and must reapply ownership, modes, and ACLs
after deployment. File synchronization can alter ACL masks.

## Self-hosted runners

- GitHub Actions and Bitbucket Pipelines are supported through self-hosted
  runners only. Each provider has its own configuration; application settings
  such as the deployment root, runner identity, and persistent state root are
  shared.
- Each enabled provider runs in its own Docker container as the site's
  `<site>_deploy` UID/GID. Only that site's Joomla tree and provider state
  directory are mounted writable.
- Runner containers do not receive the host Docker socket, privileged mode, or
  Linux capabilities. GitHub jobs run on the runner. Bitbucket uses its Linux
  Shell runtime; Docker-based pipeline steps are not supported by this
  isolation model.
- Registration credentials are supplied at runtime, not stored in checked-in
  configuration. Runner state is persisted in a root-managed host directory.
- Runner images are built from provider-distributed runner packages with
  version/checksum pinning. Docker daemon setup remains the responsibility of
  the preceding site setup step.

## Container boundaries

- nginx uses an unprivileged nginx image, listens on an unprivileged internal
  port, and mounts the Joomla tree read-only.
- PHP-FPM is intended to run as the app identity with a read-only container
  root filesystem. Any required runtime state, such as sessions, must use
  explicitly configured writable temporary storage.
- The PHP-FPM container uses the host app user's numeric UID/GID and receives
  the site group's numeric GID as a supplementary container group.
- The PHP-FPM container joins only its site's private network, publishes no
  host port, and mounts only that site's Joomla tree as writable content.
- nginx must not be able to write to Joomla content.
- In the nginx PHP location, use `try_files $uri =404;` so PHP-FPM is not asked
  to execute a script that exists only in a writable location.
- Deny PHP execution under `/images/`.

## Joomla and PHP lifecycle

The current target is Joomla 3.10 with PHP 7.4-FPM. Both are unsupported
legacy versions and do not receive normal upstream security fixes. This target
must not be represented as a currently supported or inherently safe public
production stack. A supported upgrade path is required for public exposure.

The shared PHP 7.4 image installs the Joomla-relevant `curl`, `gd`, `intl`,
`mbstring`, `mysqli`, `opcache`, `pdo_mysql`, and `zip` extensions. PHP's
bundled core extensions provide the remaining Joomla requirements such as
JSON, XML, SimpleXML, DOM, sessions, and zlib.

Installing Joomla extensions through the Joomla UI is forbidden. Extension
changes must be reviewed and delivered through code deployment. Keep PHP
write access limited to the approved Joomla directories.

## Implementation status and open items

This repository implements account/directory provisioning, a standalone
Ansible administration account script with SSH key setup, permissions,
ACLs, optional backup extraction, Docker daemon setup for Ubuntu/Debian, a
shared PHP-FPM image, one isolated PHP-FPM container per site, and optional
GitHub/Bitbucket self-hosted runner containers. `bash/site.sh` currently
runs only account/directory provisioning, backup extraction, and permissions;
the Docker, PHP-FPM container, and runner scripts exist but are not yet invoked
by it. It does not contain Compose
projects, nginx containers or reverse-proxy configuration, database setup, or
provider workflow definitions.

Still to decide or verify:

- Supply `configuration.php` through the deployment process and protect any
  database credentials it contains.
- Verify Joomla 3.10 compatibility with the chosen PHP 7.4 image and required
  extensions, understanding both versions are unsupported.
- Verify nginx and PHP-FPM access using the real container identities.
- Define database backup, restore, and credential-rotation procedures.
- Backup archives are verified (mandatory detached GPG signature from a trusted key, member validation),
  extracted into a root-only host quarantine directory, scanned with ClamAV and
  only then moved into the web root. Runner containers are deliberately not
  used for this: they hold provider credentials and deploy-user write access.
  ClamAV detects known malware only; it does not make an archive trustworthy.
