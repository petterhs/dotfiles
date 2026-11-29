# Prepotente backups to Proton Drive

## Design and scope

Restic encrypts and compresses a local, versioned repository on the system SSD.
Content deduplication reuses unchanged audiobook/book data between backups.
The official `proton-drive-cli` uploads only that encrypted repository to
`/my-files/prepotente-backups/repository-<restic-id>` in the user's Proton Drive.
Movies, TV shows and the media Downloads directory are excluded by an explicit
library allowlist. Existing encrypted migration archives are retained locally.

Included:

- Home Assistant configuration/history, Zigbee/Matter/Thread/MQTT identities/state.
- Music Assistant, Mealie, recipe queue, media application settings/databases,
  Syncthing identity/index, Nextcloud files and its PostgreSQL database.
- ReadMeABook's embedded PostgreSQL, Redis and app state as a stopped-container copy.
- PostgreSQL `hass`/`nextcloud` custom dumps and global roles.
- `/home/petter`, excluding Media, Downloads, caches, Trash and migration archive directories.
- SSH host keys for recovery. Do not blindly clone host identities onto another live server.
- Production readiness markers, installed only after matched state/DB restoration.
- Only `Audiobooks`, `Books`, and `Audiobooks-inbox` from `tank/media`.

The main book/audiobook libraries occupy about 60 GB, and Audiobooks-inbox adds
about 48 GB. The selected paths total about 108 GB before deduplication. Allow
roughly that much
plus application data/history on the SSD and cloud for the initial repository;
identical inbox/library content is deduplicated.
Future Immich/Frigate datasets are **not covered**: add their files and consistent
database exports when enabling those services.

Collection starts at 03:30–03:50 local time daily. Home controllers pause briefly
for their matched state copy and HA database dump, then resume. Other writers
pause separately; ReadMeABook may take up to its normal shutdown timeout. A ZFS
snapshot captures the book libraries. All applications resume before compression,
hashing and cloud transfer. The snapshot is mounted read-only in the collection
service's private mount namespace; only allowlisted libraries enter Restic.
Failed collection resumes previously active services, with an ExecStopPost
recovery receipt for interruption. Staging files are root-private and normally
removed afterward. A hard kill/power loss can leave private staging or an owned
`prepotente-backup-*` snapshot; inspect before removing those leftovers.

## Encryption and access

The Restic password is in `secrets/prepotente.yaml` as `backup_restic_password`,
encrypted for prepotente and the two admin recovery keys. It is installed root-only
under `/run/secrets`. **Do not generate a replacement password for an existing
repository**; use Restic's key-management procedures when rotation is required.

The isolated `proton-backup` system account can read only the encrypted repository,
not the Restic password or plaintext application state. Its Proton session is
stored through the CLI's supported `pass` backend, encrypted by a local GPG key.
That key has no passphrase so unattended boots work; filesystem access to its
state is restricted to the service account/root. It does not protect credentials
from root or compromise of the uploader account. No Proton password is placed in
Git, SOPS, command arguments or this chat; browser login handles authentication.

On an admin computer, retrieve the Restic password with:

```sh
sops decrypt --extract '["backup_restic_password"]' secrets/prepotente.yaml
```

Store it in your password manager with the recovery instructions. Do not paste
it into chat. Keep an independent admin age recovery identity; losing all copies
of the encryption password/identities makes the encrypted backup unrecoverable.

## First setup (not performed yet)

Review/build, then switch prepotente normally. No uploads or application pauses
occur until the authenticated restore check has enabled the root-owned marker.

On prepotente:

```sh
sudo prepotente-backup setup
```

Open the displayed Proton URL in your own browser and keep the SSH terminal open.
The official flow supports signing in on another device; no SSH browser tunnel
is required. After authentication:

```sh
sudo prepotente-backup verify
sudo prepotente-backup run
```

`verify` uploads a small encrypted test repository, downloads it, decrypts its
canary and compares the bytes. Only success enables the daily schedule. The
throwaway probe is then moved to Proton trash; production cloud backups are not
deleted by these jobs. `run` starts the first real backup asynchronously.

```sh
sudo journalctl -fu prepotente-backup -u prepotente-proton-upload
sudo prepotente-backup status
```

A completed local collection is not a completed cloud backup. Check `upload.json`
for the last successful upload/read-back time. Every upload reads back and hashes
its config, latest encrypted snapshot and one encrypted data pack. Local Restic
metadata integrity checks run during collection. Mobile/email failure alerts are
not configured; check status and `systemctl --failed` periodically.

## Retention and maintenance

Local retention is 14 daily, 8 weekly and 12 monthly snapshots, grouped by host
and tag. Local unused data is pruned. Cloud uploads are **additive**: they merge
immutable Restic objects and retain earlier snapshots/data/indexes even when
local pruning has removed them. The cloud therefore keeps more history and is
not bounded by the local retention settings. Review Proton storage periodically.
No destructive cloud synchronization or automatic cloud pruning is configured.
A new repository identity gets a new remote folder, preventing accidental mixing
of unrelated repositories. Repo format upgrades require checking transport and
restores again; do not treat this as a live mounted Restic cloud backend.

A shared filesystem lock keeps upload and repository modification apart. The
local encrypted copy remains useful during a network outage; upload failure is
reported as a failed systemd service and retried by the next successful collection.

## Recovery

Sign into Proton Drive and download the complete `repository-<restic-id>` folder
using the official CLI or web client. Obtain the matching Restic password from
your password manager/admin SOPS identity. Put that password in a private local
file and use `RESTIC_PASSWORD_FILE`, not a command-line password argument.

Create an empty `locks` subdirectory if the download omitted it, then use
`restic -r /path/to/downloaded-repository check`, `snapshots`, and `restore` into
an **empty recovery directory**. Snapshot paths retain the stable prefix
`/var/lib/prepotente-backup/staging/`: `state/`, `databases/`, `home/`, `system/`
and `media/`. Inspect ownership and generated Nix symlinks before installing.
`system/readiness/` contains the four saved `/var/lib/prepotente-*-ready` markers;
install those only after their application files and databases are fully restored.
Re-authenticate the publisher and run its small verification again after recovery.

Stop affected applications before restoring matched data. Restore PostgreSQL
custom dumps into correctly owned empty databases using `pg_restore`; do not
copy dumps over a live PostgreSQL cluster. Restore ReadMeABook's embedded DB with
its container stopped and a compatible image. Rebuild NixOS to regenerate
store-backed files. Preserve radio/controller identity and avoid duplicate live
controllers or cloned Syncthing identities. No automatic in-place restore exists.

## Updating this setup

Production configuration: `modules/hosts/prepotente-backups.nix`.
Implementation: `scripts/prepotente-backup.py`.
When adding a persistent service, update its state paths, writers and DB exports
here and document recovery. Keep the explicit media allowlist; do not replace it
with the whole media pool. Never upload plaintext staging or the secret store.
