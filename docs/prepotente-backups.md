# Prepotente backups to Proton Drive

## Design and scope

**Manual backups only.** No backup timer or boot-start backup is configured.
Run `sudo prepotente-backup run` when you want a fresh collection and upload.

Restic encrypts and compresses a local, versioned repository on the system SSD.
Content deduplication reuses unchanged audiobook/book data between backups.
The official `proton-drive-cli` uploads only that encrypted repository to
`/my-files/prepotente-backups/repository-<restic-id>` in the user's Proton Drive.
The media allowlist keeps the backup focused on books and audio rips.
See [the backup module](../modules/hosts/prepotente-backups.nix) for the
configured paths and services.

The repository includes the following data.

- Home Assistant configuration/history, Zigbee/Matter/Thread/MQTT identities/state.
- Music Assistant, Mealie, recipe queue, media application settings/databases,
  Syncthing identity/index, Nextcloud files and its PostgreSQL database.
- ReadMeABook's embedded PostgreSQL, Redis and app state as a stopped-container copy.
- PostgreSQL `hass`/`nextcloud` custom dumps and global roles.
- The server user's home directory, excluding Media, Downloads, caches, Trash
  and migration archives.
- SSH host keys for recovery. Do not blindly clone host identities onto another live server.
- Production readiness markers, installed only after matched state/DB restoration.
- `Audiobooks`, `Books`, `Audiobooks-inbox` and `Rips/audio` from `tank/media`.
- Immich photos and videos from `tank/immich` and its PostgreSQL export.
- Seerr, Maintainerr, Decluttarr, Pinchflat NGX and ARM configuration.

Movies, TV, Downloads, downloaded YouTube media, video rips and Frigate are
outside the backup scope. Before the first run, check current source sizes and
allow room for staging, the local encrypted repository and its cloud copy.

During a manual collection, home controllers pause briefly
for their matched state copy and HA database dump, then resume. Other writers
pause separately; ReadMeABook may take up to its normal shutdown timeout. A ZFS
snapshot captures the book libraries and a simultaneous snapshot captures Immich.
All applications resume before compression,
hashing and cloud transfer. The snapshot is mounted read-only in the collection
service's private mount namespace; only allowlisted libraries enter Restic.
Failed collection resumes previously active services, with an ExecStopPost
recovery receipt for interruption. Staging files are root-private and normally
removed afterward. A hard kill/power loss can leave private staging or an owned
`prepotente-backup-*` snapshot; inspect before removing those leftovers.

## Encryption and access

The Restic password is the SOPS entry `backup_restic_password` in
`secrets/prepotente.yaml`. The decrypted file is root-only under `/run/secrets`.
Use Restic's key-management procedures when rotating an existing repository.

The isolated `proton-backup` account reads the encrypted repository. Its Proton
session is stored in the CLI's GPG-backed `pass` store with access restricted
to the service account and root. Authenticate to Proton through the browser
login flow.

On an admin computer, retrieve the Restic password with:

```sh
sops decrypt --extract '["backup_restic_password"]' secrets/prepotente.yaml
```

Store the password in your password manager with the recovery instructions and
keep an independent admin age recovery identity.

## First setup

Build and switch prepotente, then set up Proton login and verify a test restore.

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

`verify` uploads and downloads a small encrypted test repository, decrypts its
canary and compares the bytes. The probe then moves to Proton trash. `run`
starts the backup asynchronously and starts the upload after collection succeeds.

```sh
sudo journalctl -fu prepotente-backup -u prepotente-proton-upload
sudo prepotente-backup status
```

Use `status` to check the last successful collection and upload separately.
Every successful upload reads back and hashes the repository config, latest
encrypted snapshot and one encrypted data pack. Check `systemctl --failed` for
failed jobs.

## Progress and manual upload-only retry

If collection succeeded and upload failed, retry the existing repository:

```sh
sudo prepotente-backup retry-upload
sudo journalctl -fu prepotente-proton-upload
```

The retry reuses the current encrypted repository. It content-checks and skips
matching files in Proton and uploads missing or differing objects.

Local collection prints byte percentage, GB processed, file counts and Restic's
estimated remaining time. Upload prints object percentage and processed/total,
uploaded/skipped/failed/queued counts and current-file percentages every ten
seconds. Upload percentage measures objects, including directories and
metadata. Skip checks can spend time reading local files. Read-back verification
has its own progress stage.

For upload failures, inspect `last-transfer-output.txt` and
`last-command-error.txt` privately in the uploader's state directory.
Share the journal's numeric progress or a redacted error summary.

## Retention and maintenance

Local collection prunes unused data according to the retention policy in the
[backup implementation](../scripts/prepotente-backup.py). A shared lock keeps
upload and local repository modification apart.

Cloud uploads merge encrypted objects additively, so remote snapshots, packs,
indexes and encrypted key files can survive local pruning. Review cloud usage
periodically. When rotating credentials, review retained cloud keys as well as
local keys. Each new repository ID gets its own remote folder. Verify uploads
and restores after a repository format upgrade.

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

When adding a persistent service, review its state paths and writers in the
[backup module](../modules/hosts/prepotente-backups.nix), and its database
exports in the [backup implementation](../scripts/prepotente-backup.py).
Document how to restore the new state and database together. Keep the explicit
media allowlist and upload only the encrypted repository.
