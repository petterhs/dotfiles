{
  config,
  lib,
  pkgs,
  ...
}:
let
  ready = "/var/lib/prepotente-media-ready";
  # Keep the webhook destination and the namespace's LAN exception in sync.
  homeAssistantAddress = "192.168.68.71";
  allowQbittorrentWebui = pkgs.writeShellApplication {
    name = "allow-qbittorrent-webui";
    runtimeInputs = [
      pkgs.iproute2
      pkgs.iptables
    ];
    text = ''
      rule=(-i veth-proton -s ${config.vpnNamespaces.proton.bridgeAddress}/32 -p tcp --dport 8080 -j ACCEPT)
      ip netns exec proton iptables -w -C INPUT "''${rule[@]}" ||
        ip netns exec proton iptables -w -I INPUT 1 "''${rule[@]}"
    '';
  };
  hook = pkgs.writeShellApplication {
    name = "qb-on-finish";
    runtimeInputs = with pkgs; [
      curl
      jq
    ];
    text = ''
      jq -n --arg torrent "$1" '{torrent: $torrent}' |
        curl --fail --silent --show-error -H 'Content-Type: application/json' \
          --data-binary @- http://${homeAssistantAddress}:8123/api/webhook/qbittorrent
    '';
  };
  mediaService = name: {
    requires = [ "prepotente-storage-ready.service" ];
    bindsTo = [ "prepotente-storage-ready.service" ];
    after = [ "prepotente-storage-ready.service" ];
    unitConfig.ConditionPathExists = ready;
    serviceConfig = {
      UMask = lib.mkForce "0002";
      StateDirectoryMode = "0700";
      ProtectHome = lib.mkForce "tmpfs";
      BindPaths = [ "/srv/storage/media:/home/petter/Media" ];
    };
  };
  settings = port: {
    server = {
      bindaddress = "0.0.0.0";
      inherit port;
      enablessl = false;
      urlbase = "";
    };
  };
in
{
  imports = [ ../common/workarounds.nix ];
  hardware.graphics = {
    enable = true;
    extraPackages = [ pkgs.intel-media-driver ];
  };
  users.groups.media.gid = 2000;
  users.users.petter.extraGroups = [ "media" ];
  users.users.jellyfin.extraGroups = [
    "render"
    "media"
  ];
  users.users.audiobookshelf.extraGroups = [ "media" ];
  users.users.calibre-web.extraGroups = [ "media" ];
  users.users.sonarr.extraGroups = [ "media" ];
  users.users.radarr.extraGroups = [ "media" ];
  users.users.bazarr.extraGroups = [ "media" ];
  users.users.qbittorrent.extraGroups = [ "media" ];
  systemd.tmpfiles.rules = [ "L /home/petter/Media - - - - /srv/storage/media" ];

  services.jellyfin = {
    enable = true;
    openFirewall = true;
  };
  services.audiobookshelf = {
    enable = true;
    host = "0.0.0.0";
    port = 8000;
    openFirewall = true;
  };
  services.calibre-web = {
    enable = true;
    listen.ip = "0.0.0.0";
    openFirewall = true;
    options.calibreLibrary = "/home/petter/Media/Books";
  };
  services.sonarr = {
    enable = true;
    dataDir = "/mediaconfs/sonarr";
    settings = settings 8989;
    openFirewall = true;
  };
  services.radarr = {
    enable = true;
    dataDir = "/mediaconfs/radarr";
    settings = settings 7878;
    openFirewall = true;
  };
  services.prowlarr = {
    enable = true;
    settings = settings 9696;
    openFirewall = true;
  };
  services.bazarr = {
    enable = true;
    openFirewall = true;
    settings = {
      general = {
        ip = "0.0.0.0";
        port = 6767;
        base_url = "";
      };
      sonarr.ip = "127.0.0.1";
      radarr.ip = "127.0.0.1";
    };
  };
  services.qbittorrent = {
    enable = true;
    openFirewall = false;
  };
  systemd.services =
    lib.genAttrs [
      "jellyfin"
      "audiobookshelf"
      "calibre-web"
      "sonarr"
      "radarr"
      "bazarr"
      "qbittorrent"
    ] mediaService
    // {
      jellyfin = lib.mkMerge [
        (mediaService "jellyfin")
        {
          environment.LIBVA_DRIVER_NAME = "iHD";
          serviceConfig = {
            DevicePolicy = "closed";
            DeviceAllow = [ "/dev/dri/renderD128 rw" ];
          };
        }
      ];
      prowlarr = {
        requires = [ "prepotente-storage-ready.service" ];
        after = [ "prepotente-storage-ready.service" ];
        bindsTo = [ "prepotente-storage-ready.service" ];
        unitConfig.ConditionPathExists = ready;
        serviceConfig.StateDirectoryMode = "0700";
      };
      qbittorrent = lib.mkMerge [
        (mediaService "qbittorrent")
        {
          partOf = [ "proton.service" ];
          path = [ hook ];
          vpnConfinement = {
            enable = true;
            vpnNamespace = "proton";
          };
          serviceConfig = {
            RestrictNamespaces = lib.mkForce false;
            # Recover from crashes without restarting an intentional stop.
            Restart = "on-failure";
            RestartSec = 10;
          };
        }
      ];
      proton = {
        # VPN-Confinement replaces the filter table on reload.
        postStart = lib.getExe allowQbittorrentWebui;
        serviceConfig.ExecReload = lib.mkAfter [ (lib.getExe allowQbittorrentWebui) ];
      };
      caddy.unitConfig.ConditionPathExists = ready;
      docker-readmeabook = {
        requires = [ "prepotente-storage-ready.service" ];
        after = [ "prepotente-storage-ready.service" ];
        bindsTo = [ "prepotente-storage-ready.service" ];
        unitConfig.ConditionPathExists = ready;
      };
    };
  vpnNamespaces.proton.allowedEgress = [ homeAssistantAddress ];
  sops.secrets.proton-wireguard.restartUnits = [ "proton.service" ];

  services.caddy = {
    enable = true;
    globalConfig = "auto_https off";
    virtualHosts = {
      "http://:8080".extraConfig = "reverse_proxy 192.168.15.1:8080";
      "http://readmeabook.lab.hoem.tech".extraConfig = "reverse_proxy 127.0.0.1:3030";
    };
  };
  networking.firewall.allowedTCPPorts = [
    80
    8080
  ];
  virtualisation.oci-containers = {
    backend = "docker";
    containers.readmeabook = {
      image = "ghcr.io/kikootwo/readmeabook@sha256:d37a05bcec8da9e055b8c72ba6cfb101ec972a39215971d509e385fa51fd2dbd";
      ports = [ "127.0.0.1:3030:3030" ];
      volumes = [
        "/mediaconfs/readmeabook/config:/app/config"
        "/mediaconfs/readmeabook/cache:/app/cache"
        "/mediaconfs/readmeabook/pgdata:/var/lib/postgresql/data"
        "/mediaconfs/readmeabook/redis:/var/lib/redis"
        "/srv/storage/media/Downloads:/home/petter/Media/Downloads"
        "/srv/storage/media/Audiobooks:/home/petter/Media/Audiobooks"
      ];
      environment = {
        PUID = "1000";
        PGID = "2000";
        UMASK = "002";
        PUBLIC_URL = "http://readmeabook.lab.hoem.tech";
      };
      extraOptions = [
        "--add-host=host.docker.internal:host-gateway"
        "--stop-timeout=60"
      ];
    };
  };
  environment.systemPackages = [
    hook
    pkgs.libva-utils
  ];
  dotfiles.workarounds.prepotente-media-legacy-paths = {
    description = "Media applications retain legacy /home/petter/Media and /mediaconfs paths stored in their databases. Keep the media bind mounts until saved library/download paths are migrated.";
    since = "2026-11-28";
    files = [ "modules/hosts/prepotente-media.nix" ];
    removeWhen = "After deliberately updating each application's saved library/download paths and confirming access/hardlinks, remove compatibility bindings and this reminder.";
  };
  dotfiles.workarounds.readmeabook-image-pin = {
    description = "ReadMeABook still uses the migration's pinned 2026-11-28 image digest. Review upstream releases and plan an application/database backup before updating it.";
    since = "2026-11-28";
    files = [ "modules/hosts/prepotente-media.nix" ];
    removeWhen = "After a deliberate application upgrade replaces the initial migration digest, update/remove this reminder. Keep using an immutable image digest for reproducible deployments.";
  };
}
