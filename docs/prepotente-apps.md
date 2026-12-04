# Prepotente applications

Open the apps from Homepage over Tailscale. Nextcloud uses the
[private HTTPS setup](#writable-family-calendar) for CalDAV. The
[Homepage configuration](../modules/homelab/homepage/dashboard.nix) defines
the links for this deployment.

## First deployment

Enable **HTTPS Certificates** in the Tailscale DNS admin settings first (see
calendar setup below). Review the changes, then on prepotente:

```sh
sudo nixos-rebuild switch --flake ~/dotfiles#prepotente
systemctl --failed
```

Immich adds VectorChord to PostgreSQL 18. Plan for a brief PostgreSQL restart
when enabling it on an existing host.

| App | First action |
| --- | --- |
| Immich | Create an administrator and set up phone backup. |
| Seerr | Sign in with Jellyfin, then connect Sonarr and Radarr. |
| Decluttarr | Check the journal for dry-run results. |
| Maintainerr | Add library rules if you want automated cleanup of imported media. |
| Pinchflat NGX | Create a media profile and add a YouTube source. |
| ARM | Follow the [optical disc setup](#dvdcd-ripping). |
| Calendar | Follow the [family calendar setup](#writable-family-calendar). |
| Recipe worker | Check the service status. It joins the existing queue automatically. |

Pinchflat reads its SOPS-managed `BASIC_AUTH_PASSWORD` from
`/run/secrets/pinchflat-env`. The ARM and Maintainerr proxy reads a password
hash from the separate `homelab-admin-env` secret. See the
[app module](../modules/hosts/prepotente-extra-media.nix) for the configured
username. If you rotate a password shared by both, update its value and hash
together.

ARM has a separate application login. Set a new password during first setup.
Keep the outer proxy authentication in place and direct app ports bound to
loopback. Review upstream session-key handling before exposing ARM beyond
Tailscale.

Seerr can use the existing Jellyfin account. In its setup, use
`http://127.0.0.1:8096` for Jellyfin and localhost ports 8989/7878 for
Sonarr/Radarr. Retrieve those apps' API keys privately from their settings.
Set their external links to the existing Sonarr/Radarr lab names.

## Photos, media and resources

Immich originals, uploads, thumbnails and its own exports live on
`/srv/storage/immich`. The native module manages its PostgreSQL role and a
private Redis socket, without hardcoded database passwords. Its settings remain
editable in the UI. Intel Quick Sync is available through `/dev/dri/renderD128`;
select Quick Sync in video-transcoding settings if you want hardware encoding.

Pinchflat's database/configuration is under `/var/lib/pinchflat-ngx`; downloads
are under `/srv/storage/media/YouTube`. This is the requested NGX fork, not the
upstream Pinchflat package. Add that directory as a Jellyfin library if desired.

The recipe worker shares the existing authenticated queue and processes one job
at a time with Whisper and OCR. Its settings live in
[prepotente-apps.nix](../modules/hosts/prepotente-apps.nix). If photo imports,
DVD transcoding or recipe jobs compete for resources, check the systemd limits
in the [photos module](../modules/hosts/prepotente-photos.nix) and
[media app module](../modules/hosts/prepotente-extra-media.nix).

## Cleanup tools

Decluttarr monitors stalled/failed downloads through Sonarr/Radarr. API keys are
read from their existing config files using systemd credentials and rendered
only into a private runtime config; they never enter the Nix store. It has no
separate web interface, so its Homepage entry opens Sonarr's queue.
`general.test_run = true` is intentional. Review logs before changing that in
`modules/hosts/prepotente-decluttarr.nix`; do not enable deletion as part of an
unrelated update. No automatic searches or broad cleanup jobs are configured.

Maintainerr handles rules about an already-imported library, rather than failed
downloads. It supports Jellyfin. No server connections, deletion rules, or
retention policies are supplied automatically. Configure only if useful after
Seerr/Decluttarr are working.

## DVD/CD ripping

The [app module](../modules/hosts/prepotente-extra-media.nix) matches one optical
drive by serial number. Update the match if you replace the drive. Host udev
supplies `/dev/arm-optical` and `/dev/arm-optical-generic` and starts disc jobs.
The container receives only those optical devices and the permissions needed
by its tools.

After switching, check the aliases and start ARM when ready:

```sh
ls -l /dev/arm-optical /dev/arm-optical-generic
sudo systemctl start docker-arm
```

Open ARM through Homepage, finish setup, check that `/dev/sr0` appears, then try
one disc. Insertions start a rip while the ARM container is running.
For an already-inserted disc, use `sudo systemctl start arm-disc@sr0` after setup.
After a reboot ARM stays off until started manually. Stop it after jobs finish:
`sudo systemctl stop docker-arm`.

Video output stays under `/srv/storage/media/Rips/video` and audio output under
`/srv/storage/media/Rips/audio`. Review each rip before importing it into a
library. Standard audio CDs produce individual tracks.

### MP3 audiobook discs

Use the host to import data CDs containing encoded MP3 files. This preserves
the original files and tags. ARM's data-disc path requires a filesystem mount
that the restricted container cannot perform. Test DVD filesystem support
separately from standard audio CD ripping.

For MP3 discs, stop ARM before inserting the disc so it does not auto-eject it:
`sudo systemctl stop docker-arm`. The host includes `bsdtar` from libarchive,
which reads ISO9660 directly without a filesystem mount or root privileges.
As a user in the `media` group, choose a **new** folder name and extract:

```sh
(
set -e
umask 007
book_dir="/srv/storage/media/Rips/audio/BOOK-TITLE"
mkdir -- "$book_dir"
bsdtar -xvf /dev/arm-optical --no-same-owner --no-same-permissions --safe-writes -C "$book_dir"
find "$book_dir" -type d -exec chmod 2770 {} +
find "$book_dir" -type f -exec chmod 0660 {} +
)
```

Keep partial output separate if the command fails. After successful extraction,
check the files and copy/move the completed folder into `media/Audiobooks` under
a unique book name, preserving existing library folders. Scan the library in
Audiobookshelf if it does not appear automatically. This preserves MP3 tags and
quality and does not create an ARM ripping job.

If Audiobookshelf reports a permission error, check that the imported book is
in group `media` and that its directories and files have the modes set above.
Audiobookshelf runs with access through the `media` group.

## Writable family calendar

Log in to Nextcloud, open Calendar, and create **Family**. To share a writable
calendar, give each family member a regular Nextcloud account and grant it edit
permission on the calendar.

Keep Tailscale connected on calendar devices, including at home.
Android can sync Nextcloud through [DAVx5](https://www.davx5.com/tested-with/nextcloud),
using a device-specific Nextcloud app password and the `/remote.php/dav` base URL.
For private HTTPS, enable **HTTPS Certificates** in the [Tailscale DNS admin
settings](https://login.tailscale.com/admin/dns), then rebuild/switch prepotente.
Caddy obtains and renews the node certificate through the local Tailscale daemon.
Use the `httpsHost` hostname in the
[Nextcloud module](../modules/hosts/prepotente-nextcloud.nix) as the CalDAV
server. The HTTP Nextcloud hostname redirects there.

On iPhone, connect Tailscale and first open that HTTPS URL in Safari to check
that there is no certificate error. Create a device-specific app password in
Nextcloud's Personal settings → Security. In iOS Settings → Apps → Calendar →
Calendar Accounts → Add Account → Other → Add CalDAV Account, use server
`<host>.<tailnet>.ts.net`, your **Nextcloud** username and that app password.
Keep SSL enabled on port 443. If discovery needs a full account URL, use
`https://<host>.<tailnet>.ts.net/remote.php/dav/principals/users/<username>/`
in Advanced Settings with your actual server and username.
Select the Family calendar, then test creating an event from both the phone and
Nextcloud. A public `.ics` subscription cannot provide edits.

[Tailscale/Caddy certificate integration](https://tailscale.com/kb/1190/caddy-certificates)
and [Nextcloud iOS setup](https://docs.nextcloud.com/server/stable/user_manual/en/groupware/sync_ios.html)
are the upstream references.

## Accounts and SSO

[jfa-go](https://github.com/hrfee/jfa-go) provides Jellyfin invitation/onboarding
links. [Authentik](https://docs.goauthentik.io/add-secure-apps/flows-stages/stages/invitation/)
provides invitation flows and can centralize browser logins for compatible apps;
Authelia is another option. Verify sign-in support for each TV client, mobile
app and CalDAV client before relying on shared browser authentication. Seerr
supports Jellyfin sign-in.

When adding persistent apps, review [backup scope](prepotente-backups.md).

## Live radio in Music Assistant

The NixOS package includes the Radio Browser provider. After switching, open
Music Assistant → Settings → Music sources → Add music source → Radio Browser
and save; no account is required. Browse Radio Browser, search for NRK P1/P2/P3,
NRK Sport or P4, then choose **Add to library** for stations you want in Radio.
P4 is a separate broadcaster. If a directory entry is stale, use Radio → menu →
Add item from URL with a current direct stream from [NRK](https://lyd.nrk.no/).
See the [Music Assistant provider guide](https://www.music-assistant.io/music-providers/radio-browser/).

## Updating

Native Immich, Seerr, Maintainerr and Nextcloud Calendar follow the flake's
nixpkgs input. Update Pinchflat NGX and ARM image digests in the
[media app module](../modules/hosts/prepotente-extra-media.nix).
Decluttarr's stable `latest` branch commit and source hash are pinned in
`pkgs/decluttarr/default.nix`. Review upstream releases, update tag comments and
digests/source hash together, then build and check startup. Do not replace these
with floating `latest` tags. Any future temporary bug bypass must also enter
the repository's workaround registry and emit a rebuild reminder.
