{
  lib,
  pkgs,
  ...
}:
let
  ready = "/var/lib/prepotente-home-control-ready";
in
{
  imports = [
    ../homelab/home-assistant
    ../homelab/zigbee2mqtt
    ../homelab/mosquitto
    ../homelab/matter/matter.nix
  ];
  nixpkgs.overlays = [ (import ../../overlays/home-assistant-custom.nix) ];
  hardware.bluetooth.enable = true;
  hardware.bluetooth.powerOnBoot = true;
  services.avahi = {
    enable = true;
    nssmdns4 = true;
    openFirewall = true;
  };
  services.matter-server.openFirewall = true;
  services.home-assistant.customLovelaceModules = with pkgs.home-assistant-custom-lovelace-modules; [
    calendar-card-pro
    kiosk-mode
    mediocre-hass-media-player-cards
    simple-tabs
  ];
  services.home-assistant.config.lovelace.dashboards.dashboard-hjem-preview = {
    mode = "yaml";
    title = "Hjem – forhåndsvisning";
    icon = "mdi:home-edit-outline";
    filename = "hjem-preview.yaml";
    require_admin = true;
    show_in_sidebar = true;
  };
  # Sonos speakers send subscription events back to Home Assistant on this port.
  networking.firewall.interfaces.eno1.allowedTCPPorts = [ 1400 ];
  systemd.services =
    lib.genAttrs
      [
        "home-assistant"
        "zigbee2mqtt"
        "mosquitto"
        "matter-server"
        "otbr-agent"
        "otbr-web"
        "otbr-spinel-tcp-proxy"
      ]
      (_: {
        unitConfig.ConditionPathExists = ready;
      })
    // {
      home-assistant = {
        unitConfig.ConditionPathExists = ready;
        requires = [ "postgresql.target" ];
        after = [ "postgresql.target" ];
      };
      zigbee2mqtt = {
        unitConfig.ConditionPathExists = ready;
        # Keep the restored network identity and GUI settings outside the store.
        serviceConfig.ExecStartPre = lib.mkForce "${pkgs.coreutils}/bin/test -s /var/lib/zigbee2mqtt/configuration.yaml";
      };
    };
  services.caddy.virtualHosts = {
    "http://hass.lab.hoem.tech".extraConfig = "reverse_proxy 127.0.0.1:8123";
    "http://z2m.lab.hoem.tech".extraConfig = "reverse_proxy 127.0.0.1:8521";
    "http://otbr.lab.hoem.tech".extraConfig = "reverse_proxy 127.0.0.1:8094";
  };
  dotfiles.workarounds.zigbee-restored-config = {
    description = "Preserve restored Zigbee2MQTT YAML rather than overwrite its network key/PAN identity and GUI settings at service startup. Pairing is closed by the cutover installer.";
    since = "2026-11-29";
    files = [
      "modules/hosts/prepotente-home-control.nix"
    ];
    removeWhen = "After adopting a secrets-aware declarative Zigbee config that preserves network identity, replace the startup override and verify coordinator continuity.";
  };
}
