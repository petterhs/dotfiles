# no-kon-lx-016 specific configuration
{ config, pkgs, inputs, ... }:
{
  # Hostname
  networking.hostName = "no-kon-lx-016";

  # Allow unsupported system
  nixpkgs.config.allowUnsupportedSystem = true;

  # NetworkManager with SSTP plugin
  networking.networkmanager = {
    enable = true;
    plugins = [ pkgs.networkmanager-sstp ];
  };

  # Queue worker. Reuse the encrypted queue environment; it must contain
  # QUEUE_TOKEN, as configured for littleboy.
  sops.secrets."family-recipe-importer-worker.env" = {
    key = "family_recipe_importer_env";
    path = "/run/secrets/family-recipe-importer-worker.env";
    owner = "s27731";
    group = "users";
    mode = "0400";
  };

  systemd.services.recipe-video-worker = {
    description = "Family recipe video import worker";
    wantedBy = [ "multi-user.target" ];
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    serviceConfig = {
      User = "s27731";
      Group = "users";
      EnvironmentFile = "/run/secrets/family-recipe-importer-worker.env";
      ExecStart = "${inputs.family-recipe-importer.packages.${pkgs.stdenv.hostPlatform.system}.default}/bin/recipe-video-worker --queue http://prepotente:8088 --worker-id no-kon-lx-016";
      Restart = "on-failure";
      RestartSec = 30;
      TimeoutStopSec = 30;
    };
  };

  # User configuration
  users.users.s27731 = {
    isNormalUser = true;
    description = "petter";
    extraGroups = [
      "networkmanager"
      "wheel"
      "dialout"
      "docker"
      "wireshark"
      "adbusers"
    ];
    packages = with pkgs; [
      firefox
    ];
  };

  # XDG Portal GTK service configuration
  systemd.user.services.xdg-desktop-portal-gtk = {
    serviceConfig = {
      Restart = "on-failure";
      RestartSec = 2;
    };
  };

  # Nix trusted users
  nix.extraOptions = ''
    trusted-users = root s27731
  '';

  services.syncthing = {
    enable = true;
    openDefaultPorts = true;
    user = "s27731";
    group = "users";
    dataDir = "/home/s27731/.local/share/syncthing";
    configDir = "/home/s27731/.config/syncthing";
  };

  networking.firewall.allowedTCPPorts = [ 8384 ];
  networking.firewall.allowedUDPPorts = [ 22000 21027 ];
}
