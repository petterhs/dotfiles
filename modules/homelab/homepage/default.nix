{
  config,
  lib,
  pkgs,
  ...
}:
let
  base =
    if config.homelab.labDomain != null then config.homelab.labDomain else config.networking.hostName;
in
{
  imports = [ ./dashboard.nix ];
  # Nextcloud module enables nginx and adds cloud.* vhost. Override that vhost to listen only on 81
  # so Caddy can bind to 80 and proxy cloud.* to nginx.
  services.nginx.virtualHosts."cloud.${base}" = {
    listen = [
      {
        port = 81;
        addr = "127.0.0.1";
      }
    ];
  };

  services.caddy = {
    enable = true;
    globalConfig = "auto_https off";
    virtualHosts = {
      "http://home.${base}" = {
        extraConfig = "reverse_proxy 127.0.0.1:8082";
      };
      "http://qb.${base}" = {
        # Namespace address, not the LAN address. See modules/homelab/qbittorrent-vpn.
        extraConfig = "reverse_proxy ${config.vpnNamespaces.proton.namespaceAddress}:8080";
      };
      "http://syncthing.${base}" = {
        extraConfig = ''
          reverse_proxy 127.0.0.1:8384 {
            header_up Host 127.0.0.1
          }
        '';
      };
      "http://hass.${base}" = {
        extraConfig = "reverse_proxy 127.0.0.1:8123";
      };
      "http://z2m.${base}" = {
        extraConfig = "reverse_proxy 127.0.0.1:8521";
      };
      "http://otbr.${base}" = {
        extraConfig = "reverse_proxy 127.0.0.1:8094";
      };
      "http://radarr.${base}" = {
        extraConfig = "reverse_proxy 127.0.0.1:7878";
      };
      "http://sonarr.${base}" = {
        extraConfig = "reverse_proxy 127.0.0.1:8989";
      };
      "http://prowlarr.${base}" = {
        extraConfig = "reverse_proxy 127.0.0.1:9696";
      };
      "http://bazarr.${base}" = {
        extraConfig = "reverse_proxy 127.0.0.1:6767";
      };
      "http://jellyfin.${base}" = {
        extraConfig = "reverse_proxy 127.0.0.1:8096";
      };
      "http://audiobookshelf.${base}" = {
        extraConfig = "reverse_proxy 127.0.0.1:8000";
      };
      "http://calibre.${base}" = {
        extraConfig = "reverse_proxy 127.0.0.1:8083";
      };
      "http://music.${base}" = {
        extraConfig = "reverse_proxy 127.0.0.1:8095";
      };
      "http://cloud.${base}" = {
        extraConfig = "reverse_proxy 127.0.0.1:81";
      };
      "http://mealie.${base}" = {
        extraConfig = "reverse_proxy 127.0.0.1:9000";
      };
      "http://readmeabook.${base}" = {
        extraConfig = "reverse_proxy 127.0.0.1:3030";
      };
    };
  };

  networking.firewall.allowedTCPPorts = [ 80 ];

}
