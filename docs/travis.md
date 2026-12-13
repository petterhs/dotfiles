# travis — Raspberry Pi 4 + Hermes

Headless NixOS host for Hermes Agent and `signal-cli`, talking to Mealie and the recipe queue on prepotente over Tailscale. [Hermes Agent](https://hermes-agent.nousresearch.com/)

Yes: flash a generic NixOS aarch64 SD image first, boot, then switch to this flake (`.#travis`). That is the normal Raspberry Pi workflow. Fan/case need no special Nix settings.

## 1. Flash the SD card

1. Download the current **NixOS aarch64 SD image** (see [NixOS on ARM / Raspberry Pi](https://wiki.nixos.org/wiki/NixOS_on_ARM/Raspberry_Pi)).
2. Decompress if needed (`.img.zst` → `zstd -d …`).
3. Write to the card (**double-check the device** — this wipes the target):

```bash
# Example — replace /dev/sdX with your SD device (not a partition like sdX1)
sudo dd if=nixos-sd-image-*-aarch64-linux.img of=/dev/sdX bs=64K status=progress conv=fsync
```

4. Insert the card, connect **ethernet** + power, boot the Pi 4.

## 2. First boot / SSH

On the stock SD image, set a password or inject your SSH public key so you can log in (image-dependent). Prefer ethernet for bring-up.

From another machine (shared key is already in this repo as `secrets/id_ed25519.pub` for later travis configs):

```bash
ssh root@<travis-ip>   # or nixos@… depending on the image
```

Clone this flake on the Pi (or rebuild remotely later):

```bash
git clone <your-dotfiles-url> ~/dotfiles
cd ~/dotfiles
```

## 3. Onboard sops (host age key)

Travis decrypts secrets with its **SSH host key** (same pattern as littleboy/fatman). After first boot on the stock image (or after the first switch that creates host keys):

**On travis:**

```bash
sudo cat /etc/ssh/ssh_host_ed25519_key.pub
```

**On a machine that can edit this repo:**

```bash
nix run nixpkgs#ssh-to-age -- < /path/to/travis_ssh_host_ed25519_key.pub
# → age1xxxxxxxx…
```

1. Add the age pubkey to [`.sops.yaml`](../.sops.yaml) as `&travis` under `keys:`.
2. Uncomment / add `*travis` under the `secrets/travis.yaml` creation rule (and optionally `secrets/secrets.yaml` if travis should read shared secrets later).
3. Re-encrypt travis secrets so travis can decrypt them.

   Sops in this repo uses each machine’s **SSH host key** as the age identity (`sops.age.sshKeyPaths`), not `~/.ssh/id_ed25519` (that is only for SSH login). A switch installs that identity at `~/.config/sops/age/keys.txt` and `/root/.config/sops/age/keys.txt`, which is where the `sops` command looks. After that, `sops` and `sudo sops` work with no `SOPS_AGE_*` variables. Do not set `SOPS_AGE_SSH_PRIVATE_KEY_FILE` or `SOPS_AGE_RECIPIENTS`; empty values there make sops ignore the key file.

```bash
cd ~/dotfiles
sops updatekeys secrets/travis.yaml
```

4. Fill real values (API key + Signal numbers):

```bash
cd ~/dotfiles
sops secrets/travis.yaml
```

Edit:

- `hermes_env` — dotenv block, at least:
  - `OPENROUTER_API_KEY=…` (or `ANTHROPIC_API_KEY=…`)
  - `SIGNAL_HTTP_URL=http://127.0.0.1:8080`
  - `SIGNAL_ACCOUNT=+47…` (E.164) — bot number
  - `SIGNAL_ALLOWED_USERS=…` — DM allowlist (sender UUIDs and/or E.164; match what `journalctl -u hermes-agent` shows)
  - `SIGNAL_GROUP_ALLOWED_USERS=…` — which groups Hermes reads/replies in (omit = groups off; specific base64 group IDs; or `*` for every group the bot is in)
- `signal_cli_account` — same E.164 as `SIGNAL_ACCOUNT`
- `travis_ssh_private_key` — already seeded (travis-only outbound identity)

Travis keeps the **shared** `secrets/id_ed25519.pub` in `authorizedKeys`, so your existing machines can still SSH in. Outbound `~/.ssh/id_ed25519` on travis is the travis-only key.

## 4. Deploy / update travis (do not build on the Pi)

Build on prepotente or fatman and deploy the result to the Pi. Both builders use `boot.binfmt.emulatedSystems = [ "aarch64-linux" ]` to run ARM builds.

Why it was so slow: `nixos-hardware`’s downstream `linux-rpi` is often **not** on `cache.nixos.org`, so flake updates trigger a multi-hour kernel compile. Travis is set to **mainline** `pkgs.linuxPackages` (cached) for headless use; fatman has `boot.binfmt.emulatedSystems = [ "aarch64-linux" ]`.

1. On the Pi: **stop** any local `nixos-rebuild` (Ctrl-C). Leave it reachable on the LAN.
2. Rebuild fatman once so binfmt is active: `sudo nixos-rebuild switch --flake '.#fatman'`
3. From fatman (interactive terminal — SSH/sudo will prompt for passwords):

**First deploy** (still on the stock SD image, before `petter` exists):

```bash
cd ~/dotfiles
# optional if pubkey auth is not set up on the installer image:
# export NIX_SSHOPTS="-o PreferredAuthentications=password -o PubkeyAuthentication=no"

nixos-rebuild switch --flake '.#travis' \
  --target-host nixos@192.168.68.74 \
  --use-remote-sudo
```

You will be prompted for the `nixos` SSH password, then again for sudo (same password if that is how the image is set up). After this succeeds, hostname becomes `travis`, user `petter` exists, and the shared SSH pubkey is authorized.

**Later updates from prepotente** (after first successful switch):

Update prepotente's checkout and rebuild it once to activate ARM emulation. Then run these commands on prepotente:

```bash
nixos-rebuild build --flake ~/dotfiles#travis
ssh petter@travis true
nixos-rebuild switch --flake ~/dotfiles#travis \
  --target-host petter@travis \
  --elevate=sudo --ask-elevate-password
```

If your travis SSH key is on your workstation, load it into your local SSH agent and connect to prepotente with `ssh -A petter@prepotente` for this deployment.

## 5. Link signal-cli (once)

`signal-cli` runs as user `signal-cli` with `HOME=/var/lib/signal-cli`. Link it as a secondary Signal device:

```bash
sudo -u signal-cli -H signal-cli link -n travis
```

Scan the QR code in Signal → Settings → Linked devices.

Then:

```bash
sudo systemctl restart signal-cli hermes-agent
curl -s http://127.0.0.1:8080/api/v1/check
systemctl status signal-cli hermes-agent
journalctl -u hermes-agent -f
```

Send a Signal DM from an allowlisted sender to smoke-test.

`SIGNAL_ALLOWED_USERS` must match the **sender id Hermes logs** — often a Signal UUID, not the phone number. Prefer UUIDs from `journalctl -u hermes-agent` when DMs show as unauthorized.

### Signal groups

Without `SIGNAL_GROUP_ALLOWED_USERS` in `hermes_env`, Hermes **ignores all group messages**.

| Value | Effect |
|-------|--------|
| unset | groups disabled |
| `groupId1,groupId2` | only those groups |
| `*` | every group the bot account is in |

List group IDs (base64) on travis after linking:

```bash
sudo -u signal-cli -H signal-cli -a "$(sudo tr -d '[:space:]' </run/secrets/signal-cli-account)" listGroups -d
```

(If the sops path differs, use whatever `systemctl cat signal-cli` shows for the account file.)

Add to `hermes_env` (no quotes), e.g. one trusted group or everything:

```bash
SIGNAL_GROUP_ALLOWED_USERS=*
# or:
# SIGNAL_GROUP_ALLOWED_USERS=<base64-id>,<base64-id>
```

Then redeploy (or re-run sops + activation) and `sudo systemctl restart hermes-agent`.

DM allowlist still applies to **who** may talk; group allowlist only chooses **which chats** are monitored.

### Interactive CLI / TUI

`addToSystemPackages` sets `HERMES_HOME=/var/lib/hermes/.hermes` system-wide so the CLI shares gateway state. That directory is owned by user/group `hermes`; `petter` is in the `hermes` group for access.

After adding the group (or first deploy), **re-login** (or `newgrp hermes`), then:

```bash
hermes --tui
```

Without group membership you get `PermissionError` on `/var/lib/hermes/.hermes/.env`. Workaround: `sudo -u hermes -H hermes --tui`.

## 6. Mealie and recipe queue

Set these endpoints in the SOPS `hermes_env` entry.

- `MEALIE_URL=http://mealie.lab.hoem.tech`
- `RECIPE_QUEUE_URL=http://prepotente:8088`

Keep `MEALIE_API_TOKEN` and `RECIPE_QUEUE_TOKEN` in the same encrypted entry.
Create a Mealie token at `/user/profile/api-tokens` if needed. A NixOS switch
refreshes Hermes's local dotenv file and restarts the gateway when the SOPS
entry changes.

## Layout in this repo

| Path | Role |
|------|------|
| `flake.nix` → `nixosConfigurations.travis` | aarch64 host |
| `modules/common/rpi-server.nix` | Lean headless Pi base |
| `modules/hosts/travis.nix` | Hostname, user, SSH identity |
| `modules/hosts/travis/hermes.nix` | Hermes + signal-cli |
| `hosts/travis/hardware-configuration.nix` | SD filesystem labels |
| `secrets/travis.yaml` | Encrypted travis secrets |
| `secrets/travis_id_ed25519.pub` | Travis outbound public key |
