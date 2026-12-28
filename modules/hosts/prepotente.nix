# Production replacement host; littleboy is retired.
{ pkgs, ... }:
{
  imports = [
    ../common/workarounds.nix
    ./prepotente-storage.nix
    ./prepotente-download-vpn.nix
    ./prepotente-media.nix
    ./prepotente-syncthing.nix
    ./prepotente-apps.nix
    ./prepotente-photos.nix
    ./prepotente-requests.nix
    ./prepotente-decluttarr.nix
    ./prepotente-extra-media.nix
    ./prepotente-nextcloud.nix
    ./prepotente-home-control.nix
    ./prepotente-ha-mcp.nix
    ./prepotente-entrypoints.nix
    ./prepotente-backups.nix
  ];

  nixpkgs.overlays = [ (import ../../overlays/python-flit-core.nix) ];
  dotfiles.workarounds.python-flit-core-4 = {
    description = "calibre-web, its dependencies, pydaikin, and Music Assistant fail against current Python packaging and pytest, or OOM during install checks on this 16 GiB host. Patch those packages locally.";
    since = "2026-12-25";
    upstream = "https://github.com/NixOS/nixpkgs/pull/607175";
    files = [
      "overlays/python-flit-core.nix"
      "modules/hosts/prepotente.nix"
    ];
    removeWhen = "nixos-unstable builds calibre-web and pydaikin without local patches, and Music Assistant install checks can run on this host without OOM. Remove the overlay, this entry, and rebuild Home Assistant.";
  };

  networking.hostName = "prepotente";
  networking.networkmanager.enable = true;
  networking.firewall.enable = true;

  # Build travis's aarch64 system here.
  boot.binfmt.emulatedSystems = [ "aarch64-linux" ];

  # Join as a new machine with `sudo tailscale up`; keep OpenSSH key login.
  # Do not copy littleboy's /var/lib/tailscale machine identity.
  services.tailscale = {
    enable = true;
    openFirewall = true;
  };

  # ReadMeABook uses system Docker; no rootless daemon or docker-group access
  # for petter (that would grant effective root access).
  virtualisation.docker.enable = true;

  # Root reads this host's own SSH identity for decryption. Do not import the
  # shared secrets module: it also copies an age identity into user homes.
  # Application secrets explicitly select the host-specific encrypted file.
  sops.age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];

  boot.loader.systemd-boot = {
    enable = true;
    configurationLimit = 5;
  };
  boot.loader.efi.canTouchEfiVariables = true;

  time.timeZone = "Europe/Oslo";
  i18n.defaultLocale = "en_US.UTF-8";
  console.keyMap = "no";

  users.users.petter = {
    isNormalUser = true;
    uid = 1000;
    shell = pkgs.fish;
    extraGroups = [
      "wheel"
      "networkmanager"
    ];
    # Set a private local/sudo password from the installer before rebooting.
    initialHashedPassword = "!";
    openssh.authorizedKeys.keyFiles = [ ../../secrets/id_ed25519.pub ];
  };
  programs.fish.enable = true;
  home-manager.users.petter = {
    imports = [ ../../home/programs/terminal.nix ];
    home = {
      username = "petter";
      homeDirectory = "/home/petter";
      stateVersion = "26.11";
    };
  };
  security.sudo.wheelNeedsPassword = true;
  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
    };
  };

  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];
  environment.systemPackages = with pkgs; [
    git
    vim
    rsync
    libarchive # Read/import MP3 data CDs without mounting their filesystems.
    sops
    age
    ssh-to-age
    smartmontools
    nvme-cli
  ];

  services.fstrim.enable = true;
  services.journald.settings.Journal = {
    SystemMaxUse = "512M";
    SystemMaxFileSize = "64M";
    MaxRetentionSec = "14day";
  };

  # Fresh installation; do not inherit littleboy's older state version.
  system.stateVersion = "26.11";
}
