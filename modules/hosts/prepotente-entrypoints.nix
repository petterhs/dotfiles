{ config, lib, ... }:
let
  ports = {
    home = 8082;
    qb = 8080;
    sonarr = 8989;
    radarr = 7878;
    prowlarr = 9696;
    bazarr = 6767;
    jellyfin = 8096;
    audiobookshelf = 8000;
    calibre = 8083;
    music = 8095;
    mealie = 9000;
    immich = 2283;
    seerr = 5055;
  };
  tunnelId = "51b6452b-e758-456f-9b8c-e28b40d4636c";
in
{
  imports = [
    ../homelab/lab-domain
    ../homelab/homepage/dashboard.nix
    ../homelab/audiobookshelf-public
  ];
  homelab.labDomain = "lab.hoem.tech";
  services.caddy.virtualHosts = lib.mapAttrs' (
    name: port:
    lib.nameValuePair "http://${name}.${config.homelab.labDomain}" {
      extraConfig = "reverse_proxy 127.0.0.1:${toString port}";
    }
  ) ports;
  homelab.audiobookshelfPublic = {
    enable = true;
    domain = "audio.hoem.app";
    inherit tunnelId;
  };
  sops.secrets.cloudflared-audiobookshelf = {
    sopsFile = ../../secrets/prepotente.yaml;
    restartUnits = [ "cloudflared-tunnel-${tunnelId}.service" ];
  };
  systemd.services."cloudflared-tunnel-${tunnelId}" = {
    requires = [ "audiobookshelf.service" ];
    after = [ "audiobookshelf.service" ];
  };
}
