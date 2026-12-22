# Backup archive verification and scanning

Status of each part is marked **Implemented** (in this repository today) or
**Planned** (agreed design, not yet built). Do not treat planned parts as
working infrastructure.

## Goal

An old site's backup archive must not reach the web root unless it is
(1) untampered and from a trusted signer and (2) free of known malware and
common Joomla infection signs.

## Overview

```text
 archive + .sig
      |
      v
 [Scanner VM]  (Planned)               [Target host]  (Implemented)
  verify original signature             verify scanner signature (gpgv)
  extract in isolation                  validate member paths and types
  ClamAV / Maldet scan                  extract into root-only quarantine
  Joomla heuristics                     copy into /srv/<site>/web
  Joomla core hash check
  (optional --repair)
  sign clean archive with scanner key
```

Until the scanner VM exists, the target host runs the whole chain itself
(signature, member validation, quarantine, ClamAV).

## Target host (Implemented)

Entry point: `bash/site.sh <domain> [skipUser] [skipDir] [tgzBackup] [tgzSignature]`,
logic in `bash/libs/extract-tgz.sh` and `bash/libs/dir-make.sh`.

1. `site.sh` requires a detached GPG signature whenever `tgzBackup` is given
   (default `<archive>.sig`) and fails before creating any user or directory if
   it is missing.
2. `create_quarantine_root` creates `/var/lib/automations/quarantine`
   (root:root, mode 700; override with `QUARANTINE_ROOT`) in the directory
   step. It is host-wide and outside `/srv/<site>`, so site permission changes
   never touch it. Mounting it `noexec,nosuid,nodev` is recommended.
3. `extract_tgz` then:
   - verifies the signature with `gpgv` against
     `/etc/automations/trusted-keys.gpg` (override `TRUSTED_KEYRING`); the
     keyring must be root-owned and not group/world-writable;
   - rejects absolute paths, `..` components and any member that is not a
     regular file or directory (symlinks, hardlinks, devices);
   - requires `clamscan`; fails closed if it is missing;
   - extracts into a private directory under the quarantine with
     `--no-same-owner --no-same-permissions`;
   - runs `clamscan --recursive --infected`; any finding or error aborts;
   - copies the clean tree into `web/` and always deletes the quarantine copy.
4. Permissions and ACLs are applied afterwards by `set_site_permissions`.

Required packages: `gpgv`, `clamav` (run `freshclam` regularly).

## Keys

- Signer: `gpg --detach-sign --output <archive>.sig <archive>`.
- Trusted keyring: `gpg --export <keyid> > /etc/automations/trusted-keys.gpg`,
  owned by root, mode 644. Find the id with
  `gpg --list-keys --keyid-format long`. Export public keys only.
- GPG keys (`~/.gnupg`) are unrelated to SSH keys (`~/.ssh`).
- `/etc/automations` is the root-managed config directory; it also holds
  `runners/<site>/` for the runner configuration.

## Scanner VM (Planned)

Decision: the heavy checks run on a dedicated, disposable VM so the target
needs no scanning tools and malware never touches it before approval.

- The VM verifies the original signature, extracts in isolation and runs the
  checks below. If everything passes it signs the archive with its own
  **scanner key**; otherwise it rejects it with a report.
- The target trusts the scanner key in `trusted-keys.gpg` (whether to also trust
  the original signer's key is still to be decided).
- The scanner key is the most sensitive secret in this design: keep it only on
  the scanner VM and restrict access to the scan process.
- The target keeps its cheap defence-in-depth checks (member validation,
  quarantine extraction). Only the ClamAV requirement moves off the target.
- Planned script location: `bash/scanner/scan-and-sign.sh`.

### Checks

1. ClamAV and Maldet (Linux Malware Detect) signature scans.
2. Joomla heuristics: fail on `.php` files in `images/`, `cache/` or `logs/`;
   flag patterns such as `eval(base64_decode`, `gzinflate(`, `preg_replace`
   with `/e`, unexpected `system(` or `shell_exec(`.
3. File-type allow-list: reject executables, `.so`, `.sh`, and suspicious
   `.htaccess` rules.
4. Joomla core hash check:
   - read the version from `libraries/src/Version.php` in the archive; an
     optional explicit version argument must agree with it, otherwise fail
     (the version is a parameter, not fixed to 3.10; sites may be 3.8 etc.);
   - fetch the official package for that exact version once, confirm it with
     its published checksum, cache it on the scanner VM;
   - compare every core file against it. Modified core files and unknown
     `.php` files in core directories (`administrator/`, `libraries/`,
     `includes/`) are a **hard failure**.
   - Only core is covered; extensions, templates and uploads are only
     scanned/flagged.
   - Joomla 3.10 is legacy: confirm its official packages remain downloadable.

### Optional repair (`--repair`, off by default)

- Replaces modified core files with the originals and moves unknown core-dir
  `.php` files into a report folder (never deletes them).
- Writes a log of every change, attached to the report.
- Never touches non-core files; the run still fails if the rest of the scan
  finds anything.
- The scanner key signs the repaired archive, which differs from the original.
- Rationale for opt-in: a modified core file usually means a compromise, so
  other infections are likely, and repair also undoes intentional core hacks.

## Limits

ClamAV and Maldet detect known malware only. A valid signature proves who
signed an archive, not that its contents are clean. An archive that passes is
lower risk, not trusted. Joomla 3.10 and PHP 7.4 remain unsupported legacy
software (see `AGENTS.md`).
