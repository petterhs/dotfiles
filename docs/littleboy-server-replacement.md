# littleboy → prepotente: completed migration

The production migration completed on 2026-11-29. Prepotente is independent;
littleboy is powered off with its original disks retained. Normal reboot,
storage mounts, application startup and operation with littleboy offline passed.

## Production host

- HP EliteDesk 800 G6, i5-10500, 16 GB RAM, system/application SSD.
- LAN `192.168.68.64`, Tailscale `100.101.59.51`, separate SSH/age/Tailscale identity.
- 4 TB IronWolf on direct SATA; healthy single-disk `tank`, monthly scrubbing.
- Media at `/srv/storage/media`; compatibility paths remain for existing app databases.
- HA/Zigbee/Matter/Thread/MQTT, media/download stack, Music Assistant, recipe queue,
  Mealie, Nextcloud/PostgreSQL and Syncthing are migrated and working.
- Dashboard/service DNS and public Audiobookshelf tunnel run on prepotente.
- HA MQTT uses localhost; no-kon-lx-016's recipe worker uses prepotente directly.
- The user reported Sonos callbacks working after opening TCP 1400 on the LAN interface.

## Repository cleanup

Keep the production `prepotente-*.nix` modules: these configure live services,
not one-time migration jobs. Littleboy now imports only its hardware and one
minimal retired-host configuration; no migrated applications, proxies, printers,
Docker or shared SOPS/home-manager profiles are enabled there.

The five temporary littleboy relay modules, thirteen one-time migration scripts
and unused littleboy Home Manager profile were removed from the staged change
set. Their code and the detailed migration log were archived on prepotente in:

```
/home/petter/migration-repo-backups/prepotente-migration-record-20261129.tar.gz
```

This is historical source code, not an application-data backup. Old scripts are
not installed production tools. The existing WireGuard secret-update script now
targets prepotente and sends secrets to SOPS through stdin.

The currently installed old littleboy generation/disks are untouched by this
repo cleanup. Do not turn on its old application instances alongside prepotente.
If repurposing it, remove the old authorized-key line tagged
`prepotente-media-migration` and its dedicated rsync configuration. Normal login
keys must remain. The corresponding private key on prepotente was already removed.
Old shared age identities/secrets remain on littleboy's retained disk: review
credential removal/rotation before giving away or reusing that disk.

Keep production readiness markers, storage guards, VPN confinement and legacy
path bindings. Rebuild reminders record still-needed Matter/Zigbee patches,
legacy media paths and the initial ReadMeABook image pin. Review rather than
suppress them when changing the associated packages.

## Backups

The user now wants Proton Drive backups of application state, personal files,
books and audiobooks, excluding movies/TV. See [backup setup and recovery](prepotente-backups.md).
The configuration is installed; browser authentication and the encrypted cloud
restore probe passed. The local repository is 61.68 GB (57.45 GiB). After the
initial upload reported a failed item, an upload-only retry succeeded on
2026-11-30 at 00:14 CET with all read-back checks passing. It took 9m20s and sent
about 36 MB, reusing already uploaded content.

The user chose **manual backups only**. The original nightly timer is removed
in the prepared configuration; deploy it with nixos-rebuild. Existing verified
legacy markers remain valid without another login/probe. Manual `run` collects
and uploads; `retry-upload` only retries the current encrypted repository. Do
not add a timer or resume automatic jobs without a new user request.

Existing encrypted migration archives remain at
`/home/petter/migration-backups/` on prepotente, with private staged recovery data
under `/var/lib/prepotente-restore`. Do not delete them while establishing the new
backup. The encrypted home archive holds old hidden profiles and key recovery
copies; a whole-home/host-identity overlay was deliberately avoided.

## Remaining and deferred

- Deploy fatman's prepared recipe-worker change when online; SSH previously timed out.
- The SanDisk is explicitly the user's task: do not resume copying, deduplication,
  checksumming or erasure. Its contents were not migrated as part of this work.
- Secure the SATA HDD/close the case if still awaiting mounting screws.
- The user reviews, commits and pushes repo changes themselves. No commit/push made.

## Working preferences

Proceed pragmatically, with useful matched backups and short HA/Zigbee outages.
No more preview phases or extensive disposable restore exercises. The user runs
privileged commands and nixos-rebuild switches themselves; never ask for their
sudo password. Prepare/build reviewable changes before requesting deployment.
