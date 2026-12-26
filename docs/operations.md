# Provisioning and operations

## Requirements

Provisioning changes host accounts, ownership, modes, and ACLs. Run it with
appropriate administrative privileges on the intended site host.

Required host tools include Bash, `useradd`, `usermod`, `id`, `mkdir`, `chown`,
`chmod`, `find`, `tar`, and `setfacl`. Install the operating system's ACL
package before provisioning. Run `site.sh` as root (for example, with `sudo`).

`site.sh` currently runs these steps, in order:

1. Check input (domain and flags) and derive the site prefix.
2. Create the service users.
3. Add the app user to the site user's group.
4. Create `/srv/<site>` and `/srv/<site>/web`, then extract the old site's
   backup archive into `web` if one is given (GPG signature check, member
   validation, quarantine extraction and ClamAV scan first).
5. Ensure Joomla's writable directories exist.
6. Apply ownership, modes, and ACLs.

The Docker, PHP-FPM container, and self-hosted runner steps described below are
not currently invoked by `site.sh`; their scripts remain in `bash/docker/` and
`bash/runners/` until they are added back to the flow.

## Docker installation

`bash/docker/install-docker.sh` installs the distribution's `docker.io` package
when the Docker CLI or service is missing, then enables and starts the daemon.
Automatic installation supports Ubuntu and Debian only.

If Docker installation finishes but the daemon check fails, inspect the service
and its startup log:

```sh
sudo systemctl --no-pager --full status docker.service
sudo journalctl --no-pager -u docker.service -n 50
```

The installer waits up to 30 seconds for Docker to respond and prints these
diagnostics automatically if startup still fails.

## Provision a site

From the repository root:

```sh
sudo bash bash/site.sh example.com
```

Arguments:

```text
bash/site.sh <domain> [skipExistingUser=0|1] [skipExistingDirectory=0|1] [tgzBackup] [tgzSignature]
```

- `domain` is required. The script removes the final dot-separated suffix,
  converts remaining dots to underscores, and removes characters other than
  ASCII letters, digits, and underscores. For `example.com`, the prefix is
  `example`.
- `skipExistingUser` defaults to `0`. Set it to `1` to reuse existing service
  accounts. The app user is still added to the site user's supplementary
  group.
- `skipExistingDirectory` defaults to `0`. Set it to `1` to allow existing
  directories. This is useful to rerun provisioning and reapply permissions.
- `tgzBackup` is optional. A bare filename is resolved under `/tmp`; a path
  containing `/` is used as provided.
- `tgzSignature` is the detached GPG signature of the archive. It is
  **required** whenever `tgzBackup` is given; it defaults to `<tgzBackup>.sig`.
  It is verified with `gpgv` against the keyring `/etc/automations/trusted-keys.gpg`
  (override with `TRUSTED_KEYRING`), which must be root-owned and not
  group/world-writable and contain only the keys allowed to sign backups.
  Create it with `gpg --export <keyid> > trusted-keys.gpg`; sign archives with
  `gpg --detach-sign --output <archive>.sig <archive>`. The archive is rejected
  on a bad or missing signature, on absolute or `..` member paths, and on any
  member that is not a regular file or directory (symlinks, hardlinks,
  devices). It is then extracted into a root-only quarantine directory
  (`/var/lib/automations/quarantine`, override with `QUARANTINE_ROOT`; created
  by `site.sh` in the directory-creation step), scanned
  with `clamscan` (required; the run fails if it is missing or finds anything),
  and only then copied into `web`. Mount the quarantine location
  `noexec,nosuid,nodev` where possible.

For example, to rerun setup and reapply permissions for an existing site:

```sh
sudo bash bash/site.sh example.com 1 1
```

## Resulting paths and accounts

For `example.com`, the script creates or reuses:

```text
/srv/example/
└── web/
```

It also ensures `images`, `cache`, `administrator/cache`, and `logs` exist
under `web`, without moving Joomla's directory structure.

The service accounts are `example_app`, `example_site`, and `example_deploy`.
The app account is added to the site account's supplementary group. The PHP
container must separately receive the numeric site-group GID with Docker
`group_add`; host supplementary groups are not inherited automatically.

## Ansible account and SSH directory

`bash/create_user.sh` prepares a host for management by Ansible. It is
standalone: `site.sh` does not call it, and it takes no arguments. Run it as
root:

```sh
sudo bash bash/create_user.sh
```

The account name (`ansible`) and its public key are set at the top of the
script; review the key before running it. The script:

1. Creates the `ansible` user with a home directory and `/bin/bash`, unless the
   account already exists.
2. Creates the SSH directory and `authorized_keys` file with `create_ssh_dir`
   if missing.
3. Validates the configured public key and adds it to `authorized_keys` with
   `add_ssh_keys` if it is not already there. Other keys are kept, so when rotating the key, remove the old one
   manually.
4. Installs `/etc/sudoers.d/ansible` (mode `0440`), granting passwordless sudo
   for all commands. The content is checked with `visudo -cf` in a temporary
   file first; if the check fails, any existing file is left unchanged.

Resulting files, for the default home directory:

| Path | Owner | Mode |
| --- | --- | --- |
| `/home/ansible/.ssh` | `ansible:ansible` | `0700` |
| `/home/ansible/.ssh/authorized_keys` | `ansible:ansible` | `0600` |
| `/etc/sudoers.d/ansible` | `root:root` | `0440` |

### Add SSH public keys

`bash/libs/ssh-keys-add.sh` appends public keys to a user's
`authorized_keys`. Run it directly:

```text
bash/libs/ssh-keys-add.sh [-u username] <public-key | file>...
```

```sh
# Current user, key given directly (quote it)
bash bash/libs/ssh-keys-add.sh 'ssh-ed25519 AAAA... alice'
# Another user, keys read from a file
sudo bash bash/libs/ssh-keys-add.sh -u ansible /path/to/keys.pub
```

Or source it from another script and call `add_ssh_keys` with the same
arguments. Scripts that need to add SSH keys should use this function rather
than writing to `authorized_keys` themselves:

```sh
source "$SCRIPT_DIR/libs/ssh-keys-add.sh"
add_ssh_keys -u "$user" "$key" || exit 1
```

It returns `2` for incorrect usage and `1` for other failures.

- Keys and files can be mixed. Files hold one key per line; blank lines and
  `#` comments are ignored. Lines with `authorized_keys` options, such as
  `command="..."`, are rejected.
- Without `-u`, the current user is used. Under `sudo` that is `root`, so pass
  `-u` explicitly. Adding keys for another user requires root.
- All keys are validated with `ssh-keygen` (required) before anything is
  written. Keys already present are skipped, even if their comment differs.
- `.ssh` and `authorized_keys` must already exist; otherwise it fails. It never
  creates them or changes their ownership or modes. Create them first with
  `create_ssh_dir`. Symbolic links are refused.

### `create_ssh_dir` helper

`bash/libs/ssh-dir-make.sh` is a library to be sourced, not executed.
`create_ssh_dir <username>` must run as root, or as the user whose directory is
being created:

- The user and their home directory must already exist. The home directory is
  read from the passwd database and the group is the user's primary group.
- It creates `.ssh` and `.ssh/authorized_keys` if missing, then sets their
  ownership and the modes shown above. Existing `authorized_keys` content is
  preserved; the helper itself does not add keys.
- It refuses to continue if either path is a symbolic link.
- It prints the `.ssh` path on success. It returns `2` for incorrect arguments
  and `1` for other failures, with errors on stderr.

The site service accounts are created without home directories, so this helper
is not used for them.

## Docker PHP-FPM

Not currently run by `site.sh`. When re-enabled, after provisioning and
permission setup it ensures Docker is running, builds the shared image from
`docker/php74`, and starts a per-site PHP-FPM container. For `example.com`, the container is `example_php74` and its private
Docker network is `example_private`. The container runs with the site app
user's numeric UID/GID and the site group's numeric GID, has a read-only root
filesystem, and mounts only `/srv/example/web` as writable content. PHP-FPM
listens on port 9000 within the Docker network; the script does not publish
that port on the host.

The image includes `curl`, `gd`, `intl`, `mbstring`, `mysqli`, `opcache`,
`pdo_mysql`, and `zip`. Joomla 3.10 and PHP 7.4 are unsupported legacy
versions. This setup does not add nginx, MariaDB, TLS, or Compose projects;
those must be configured separately. Re-running provisioning replaces the
managed PHP container and briefly interrupts its service.

The PHP 7.4 image uses a fixed Debian Bullseye snapshot from 2026-08-31 because
Bullseye is end-of-life and its live security mirror no longer serves
consistent package versions. The snapshot keeps builds reproducible; it does
not provide ongoing security updates. Build the image only in an environment
that can resolve and reach `snapshot.debian.org`.

The script applies ownership, modes, and ACLs as described in
[`architecture.md`](architecture.md). `setfacl` errors are fatal.

### Self-hosted runners

Not currently run by `site.sh`. Runner provisioning is optional. To enable one or both provider runners,
create a root-managed directory such as
`/etc/automations/runners/example/` containing `app.conf` and the provider
configuration files you want to enable. Files are trusted shell assignments;
keep them root-owned and not writable by the runner account. Set
`RUNNER_CONFIG_ROOT` to use a different parent directory.

`app.conf` is shared by both providers:

```bash
RUNNER_STATE_ROOT=/var/lib/automations/runners
```

`github.conf` contains the GitHub repository URL and optional runner name and
labels:

```bash
GITHUB_REPOSITORY_URL=https://github.com/OWNER/REPOSITORY
GITHUB_RUNNER_NAME=example-github
GITHUB_RUNNER_LABELS=self-hosted,linux,x64
```

Set `GITHUB_RUNNER_TOKEN` in the provisioning process environment for initial
registration. It is not required after the runner state has been persisted.

`bitbucket.conf` contains the workspace and runner UUIDs, plus the pinned
runner package version and its verified SHA-256:

```bash
BITBUCKET_WORKSPACE_UUID='{workspace-uuid}'
BITBUCKET_RUNNER_UUID='{runner-uuid}'
BITBUCKET_REPOSITORY_UUID='{repository-uuid}'
BITBUCKET_RUNNER_VERSION='VERSION'
BITBUCKET_RUNNER_SHA256='64-character-verified-sha256'
BITBUCKET_RUNNER_NAME=example-bitbucket
```

Set `BITBUCKET_OAUTH_CLIENT_ID` and `BITBUCKET_OAUTH_CLIENT_SECRET` in the
provisioning process environment. Provider configurations are independent;
only providers with a corresponding `.conf` file are started. Removing a
provider config removes its managed container on the next provisioning run;
the persisted state directory is retained. Runner image builds use
provider-published packages and verify their checksums.

Both runners execute as the site's deploy UID/GID, can write to the site's
`web` directory, and persist their state under `RUNNER_STATE_ROOT`. The host
Docker socket is never mounted. GitHub jobs and Bitbucket Linux Shell jobs run
inside their provider container; Bitbucket Docker-based pipeline steps are not
available. Use these runners only with trusted repositories: jobs can modify
the deployed site and inspect processes running under the same runner identity.
Host Docker administrators can inspect runner container environment variables,
so keep their access restricted and use provider credentials scoped to the
runner. Docker daemon setup is still performed only by the earlier site setup
step. Reprovisioning replaces each configured runner container.

## Deployment notes

- Deploy as the configured runner/deploy identity and retain explicit
  directory/file modes, for example:

  ```sh
  rsync -rlt --chmod=D2750,F640 ./build/ /srv/example/web/
  ```

- Do not use rsync options that preserve source ownership or groups.
- Reapply the provisioning permissions step after deployment. Rsync updates
  can change ACL masks.
- Provide `configuration.php` through the deployment process; do not commit
  production secrets.
- Extension installation through the Joomla administrator UI is forbidden.

## Verification and safety

For code changes, consult [`../AGENTS.md`](../AGENTS.md) for repository
validation guidance.

The file `bash/tests/reset.sh` is a destructive manual cleanup script: it
deletes `/srv/test` and removes named test accounts. Do not run it unless those
exact resources are confirmed disposable and the operation is explicitly
intended.
