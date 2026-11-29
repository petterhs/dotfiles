# Retired host. Application data stays on disk; no migrated services run here.
{ pkgs, ... }:
{
  networking.hostName = "littleboy";
  networking.networkmanager.enable = true;
  networking.firewall.enable = true;
  boot.loader.systemd-boot = {
    enable = true;
    configurationLimit = 3;
  };
  boot.loader.efi.canTouchEfiVariables = true;
  boot.supportedFilesystems = [ "ntfs" ];
  time.timeZone = "Europe/Oslo";
  i18n.defaultLocale = "en_US.UTF-8";
  console.keyMap = "no";
  users.users.petter = {
    isNormalUser = true;
    uid = 1000;
    extraGroups = [
      "wheel"
      "networkmanager"
    ];
    openssh.authorizedKeys.keyFiles = [ ../../secrets/id_ed25519.pub ];
  };
  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
    };
  };
  services.tailscale = {
    enable = true;
    openFirewall = true;
  };
  services.journald.settings.Journal = {
    SystemMaxUse = "512M";
    SystemMaxFileSize = "64M";
    MaxRetentionSec = "14day";
  };
  environment.systemPackages = with pkgs; [
    git
    vim
    rsync
  ];
  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];
  # Preserve the existing host's state version.
  system.stateVersion = "23.05";
}
