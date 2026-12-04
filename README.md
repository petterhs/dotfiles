# NixOS Dotfiles

Personal NixOS configuration with a modular, multi-host setup using flakes and home-manager.

## 🏗️ Architecture

This configuration uses a modular approach with shared common modules and host-specific overrides:

```
dotfiles/
├── modules/
│   ├── common/           # Shared configurations for all hosts
│   │   ├── nix.nix       # Nix settings, flakes, substituters
│   │   ├── system.nix    # System config (bootloader, networking, etc.)
│   │   ├── hyprland.nix  # Hyprland window manager setup
│   │   ├── development.nix # Development tools (Docker, ADB, etc.)
│   │   ├── graphical.nix # File managers, XFCE tools
│   │   ├── teams.nix     # Teams customization
│   │   └── home-manager.nix # Home-manager configuration
│   └── hosts/            # Host-specific configurations
│       ├── fatman.nix
│       ├── fatman-btc.nix # Bitcoin node (fatman only)
│       ├── littleboy.nix # Minimal retired host
│       ├── prepotente.nix # Production homelab
│       └── no-kon-lx-016.nix
├── hosts/                # Hardware-specific configurations
│   ├── fatman/
│   ├── littleboy/
│   ├── prepotente/
│   ├── travis/
│   └── no-kon-lx-016/
├── home/                 # Home-manager user configurations
│   ├── common.nix        # Shared user packages and programs
│   ├── users/            # User-specific configurations
│   └── programs/         # Program-specific configurations
├── docs/                 # Host bring-up notes (e.g. travis)
└── overlays/             # Custom package definitions
```

## 🖥️ Hosts

### fatman
- **Purpose**: Desktop workstation
- **Features**: 
  - NVIDIA graphics support
  - Bitcoin node (Bitcoind + Electrs)
  - LUKS encryption
  - Users: `petter`, `petter-work`

### littleboy
- **Purpose**: Retired homelab server; powered off with original disks retained
- Its old application/controller instances remain disabled. Do not start them
  alongside the migrated instances on prepotente.

### prepotente

- **Purpose**: Production headless homelab server
- Home Assistant, Zigbee/Matter/Thread, media services, Nextcloud and Syncthing
- Dedicated service users, local PostgreSQL peer authentication, Proton download namespace
- SSD system/application state and a single-disk ZFS media pool with monthly scrubbing
- Migration status and remaining work: [replacement guide](docs/littleboy-server-replacement.md)
- New applications, calendar sync, credentials and image updates:
  [prepotente applications](docs/prepotente-apps.md).
- Encrypted incremental Proton Drive backups succeeded and passed upload read-back checks.
  Manual backups only; no scheduled backup timer.
  Scope/setup/recovery: [prepotente backups](docs/prepotente-backups.md).
  Existing encrypted migration archives are retained.

### travis
- **Purpose**: Raspberry Pi 4 Hermes / Signal agent
- **Features**:
  - aarch64 lean headless image
  - Hermes Agent + `signal-cli`
  - Travis-only SSH identity (shared key still authorized for login)
  - Bring-up guide: [docs/travis.md](docs/travis.md)
  - User: `petter`

### no-kon-lx-016
- **Purpose**: Laptop/portable workstation
- **Features**:
  - NetworkManager with SSTP VPN support
  - Development tools (Docker, ADB, Wireshark)
  - User: `s27731`

## 🚀 Quick Start

### Build and switch configuration

For fatman:
```bash
sudo nixos-rebuild switch --flake '.#fatman'
```

For the production server:
```bash
sudo nixos-rebuild switch --flake '.#prepotente'
```

For travis (build on fatman, deploy to the Pi — see [docs/travis.md](docs/travis.md)):
```bash
# on fatman, after binfmt is enabled
nixos-rebuild switch --flake '.#travis' --target-host petter@travis --use-remote-sudo
```

For no-kon-lx-016:
```bash
sudo nixos-rebuild switch --flake '.#no-kon-lx-016'
```

### Update flake inputs
```bash
nix flake update
```

## 🎨 Features

### Window Manager
- **Hyprland** with custom configuration
- **Greetd** for login management
- **Waybar** for status bar
- **Wofi** for application launcher

### Development Environment
- **Docker** with rootless support
- **ADB** for Android development
- **Wireshark** for network analysis
- **Git** with difftastic integration
- **Neovim** with custom configuration

### Audio & Graphics
- **Pipewire** for audio
- **Bluetooth** support
- **NVIDIA** support (fatman)
- **Portal** support for file dialogs

### Home Manager Configuration
- **Shell**: Fish with custom aliases and zoxide integration
- **Terminal**: Alacritty
- **Editor**: Neovim with custom nixvim configuration
- **File Manager**: Thunar 
- **Development**: Tmux, Git with difftastic, direnv with nix-direnv
- **Productivity**: Starship prompt, fzf, bat, eza, ripgrep
- **System Monitoring**: btop, iotop, iftop, strace, lsof
- **Nix Tools**: nix-output-monitor, nvd, nixpkgs-fmt, devenv
- **Media**: imv (image viewer), vlc (video player)
- **Browsers**: Firefox, Chromium
- **Security**: Bitwarden, ProtonMail desktop client
- **Fonts**: JetBrains Mono, Iosevka, Inconsolata (Nerd Fonts)

### Security & Privacy
- **LUKS** disk encryption (nixdesktop)
- **SSH** access enabled
- **Trusted users** configured per host

## 📦 Package Management

### System Packages
System-level packages are defined in `modules/common/system.nix` and include:
- Audio/system services (pavucontrol, playerctl)
- GUI libraries (gtk3, gtk4, libadwaita)
- Portal support (xdg-desktop-portal-gtk)

### User Packages
User-specific packages are managed by home-manager in `home/common.nix` and include:
- Development tools (vim, git, alacritty)
- Productivity apps (firefox, chromium, vlc)
- System monitoring tools (btop, iotop, strace)
- Nix development tools (nix-output-monitor, nvd)

## 🔧 Custom Packages

### Teams for Linux
Custom package definition in `overlays/teams-for-linux-package.nix` with Wayland support.

### Teams Background Customization
Caddy server configuration for custom Teams backgrounds in `modules/common/teams.nix`.

## 🎯 Theming

- **Catppuccin** theme throughout the system
- **JetBrains Mono** and **Iosevka** fonts
- **Custom cursor** theme
- **4K monitor** support with proper DPI scaling

## 🔐 Security

- **Trusted users** configured per host
- **Firewall** rules for development ports
- **LUKS** encryption on fatman
- **SSH** access enabled
- **sops** decrypts with the machine SSH host key. A switch installs that key as `~/.config/sops/age/keys.txt` (and root's copy), so `sops` and `sudo sops` need no extra environment variables. `sops` and `jq` are installed on every host.

## 📝 Maintenance

### Temporary workarounds and rebuild reminders

Temporary patches, package pins used to bypass bugs, and compatibility overrides
must have an entry in `dotfiles.workarounds`. Declare the entry **next to the
implementation**, in the same host or service module, so it only affects hosts
that use the workaround. Agents making these fixes should add the entry in the
same change rather than leaving only a TODO or a pinned version.

The shared [workaround module](modules/common/workarounds.nix), imported through
`modules/common/nix.nix`, collects these entries and adds them to NixOS `warnings`.
They appear as `evaluation warning: Local workaround ...` during
`nixos-rebuild build`, `boot`, or `switch`. Each reminder includes the reason,
date added, upstream reference, affected files, and removal criteria.

Example, alongside a temporary package override:

```nix
dotfiles.workarounds.example-package-startup = {
  description = "Package startup fails in the current release; use a local patch until upstream fixes it.";
  since = "2026-11-27";
  upstream = "https://github.com/OWNER/PROJECT/issues/123";
  files = [ "modules/hosts/example.nix" ];
  removeWhen = "A release containing the upstream fix is available. Remove the override and this entry together, then verify a clean restart.";
};
```

Use a stable, descriptive ID for each workaround. `description`, `since`, and
`removeWhen` are required; `upstream` and `files` are optional. `enable` defaults
to `true` and should follow the workaround's actual condition if it is
conditional. Do not set it to `false` merely to hide a workaround that is still
applied. Routine configuration and intentional long-term version choices do not
need entries.

To inspect the list without rebuilding:

```bash
nix eval --json '.#nixosConfigurations.prepotente.config.dotfiles.workarounds'
```

After updating flake inputs, review the warnings and linked upstream issues.
Remove a workaround only after checking the unpatched/unpinned version at runtime;
a successful evaluation or build alone does not prove the original bug is fixed.
Remove its registry entry in the same change. Entries never expire or remove
fixes automatically. The Matter PAA certificate patch is the first registered
workaround; its API readiness/restart settings are separate reliability measures.

### Adding a new host
1. Create hardware configuration in `hosts/new-host/`
2. Create host-specific module in `modules/hosts/new-host.nix`
3. Add configuration to `flake.nix`

### Adding common packages
- System packages: Add to `modules/common/system.nix`
- User packages: Add to `home/common.nix`

### Updating configurations
- Common changes: Modify files in `modules/common/`
- Host-specific changes: Modify files in `modules/hosts/`

## 🐛 Troubleshooting


## 📄 License

MIT License - This configuration is for personal use. Feel free to use parts of it for your own setup.
