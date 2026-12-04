{ config, pkgs, ... }:
let
  publisher = "proton-backup";
  settings = pkgs.writeText "prepotente-backup.json" (
    builtins.toJSON {
      backupRoot = "/var/lib/prepotente-backup";
      publisherState = "/var/lib/prepotente-proton";
      inherit publisher;
      passwordFile = config.sops.secrets.prepotente-backup-password.path;
      dataset = "tank/media";
      mediaRoot = "/srv/storage/media";
      photoDataset = "tank/immich";
      photoRoot = "/srv/storage/immich";
      storageCheck = config.systemd.services.prepotente-storage-ready.serviceConfig.ExecStart;
      libraries = [
        "Audiobooks"
        "Books"
        "Audiobooks-inbox"
        "Rips/audio"
      ];
      readinessPaths = [
        "/var/lib/prepotente-media-ready"
        "/var/lib/prepotente-apps-ready"
        "/var/lib/prepotente-nextcloud-ready"
        "/var/lib/prepotente-home-control-ready"
      ];
      homeUnits = [
        "home-assistant"
        "zigbee2mqtt"
        "matter-server"
        "mosquitto"
        "otbr-web"
        "otbr-agent"
        "otbr-spinel-tcp-proxy"
      ];
      homePaths = [
        "var/lib/hass"
        "var/lib/zigbee2mqtt"
        "var/lib/private/matter-server"
        "var/lib/mosquitto"
        "var/lib/thread"
      ];
      appUnits = [
        "syncthing"
        "music-assistant"
        "mealie"
        "family-recipe-importer-queue"
        "family-recipe-importer-worker"
        "seerr"
        "maintainerr"
        "decluttarr"
        "immich-server"
        "immich-machine-learning"
        "docker-pinchflat-ngx"
        "docker-arm"
        "jellyfin"
        "audiobookshelf"
        "calibre-web"
        "sonarr"
        "radarr"
        "prowlarr"
        "bazarr"
        "qbittorrent"
        "docker-readmeabook"
        "nextcloud-cron.timer"
        "nextcloud-cron"
        "phpfpm-nextcloud"
      ];
      appPaths = [
        "var/lib/private/music-assistant"
        "var/lib/private/mealie"
        "var/lib/private/family-recipe-importer"
        "var/lib/jellyfin"
        "var/lib/audiobookshelf"
        "var/lib/calibre-web"
        "var/lib/qBittorrent"
        "var/lib/bazarr"
        "var/lib/private/prowlarr"
        "mediaconfs/sonarr"
        "mediaconfs/radarr"
        "mediaconfs/readmeabook"
        "var/lib/nextcloud"
        "var/lib/private/seerr"
        "var/lib/private/maintainerr"
        "var/lib/private/decluttarr"
        "var/lib/immich"
        "var/lib/pinchflat-ngx"
        "var/lib/arm"
      ];
    }
  );
  command = pkgs.writeShellApplication {
    name = "prepotente-backup";
    runtimeInputs = with pkgs; [
      python3
      restic
      rsync
      coreutils
      util-linux
      systemd
      gnupg
      pass
      proton-drive-cli
      postgresql_18
      config.boot.zfs.package
    ];
    text = ''exec python3 ${../../scripts/prepotente-backup.py} ${settings} "$@"'';
  };
in
{
  sops.secrets.prepotente-backup-password = {
    sopsFile = ../../secrets/prepotente.yaml;
    key = "backup_restic_password";
    owner = "root";
    mode = "0400";
  };
  users.groups.${publisher} = { };
  users.users.${publisher} = {
    isSystemUser = true;
    group = publisher;
    home = "/var/lib/prepotente-proton";
  };
  systemd.tmpfiles.rules = [
    "d /var/lib/prepotente-backup 0710 root ${publisher} -"
    "f /var/lib/prepotente-backup/repository.lock 0640 root ${publisher} -"
    "d /var/lib/prepotente-proton 0700 ${publisher} ${publisher} -"
  ];
  environment.systemPackages = [ command ];
  systemd.services.prepotente-backup = {
    description = "Collect consistent state and encrypted incremental book/server backup";
    requires = [
      "prepotente-storage-ready.service"
      "postgresql.service"
    ];
    after = [
      "prepotente-storage-ready.service"
      "postgresql.service"
    ];
    unitConfig = {
      OnSuccess = "prepotente-proton-upload.service";
    };
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${command}/bin/prepotente-backup collect";
      ExecStopPost = "${command}/bin/prepotente-backup resume";
      UMask = "0077";
      PrivateTmp = true;
      PrivateMounts = true;
      ProtectSystem = "full";
      TimeoutStartSec = "4h";
      TimeoutStopSec = "5min";
      Nice = 10;
      IOSchedulingClass = "idle";
    };
  };
  systemd.services.prepotente-proton-upload = {
    description = "Upload encrypted Restic repository to Proton Drive";
    wants = [ "network-online.target" ];
    after = [
      "network-online.target"
      "prepotente-backup.service"
    ];
    # Manual upload-only retry uses an already completed local repository.
    unitConfig.ConditionPathExists = "/var/lib/prepotente-backup/repository-id.json";
    serviceConfig = {
      Type = "oneshot";
      User = publisher;
      Group = publisher;
      ExecStart = "${command}/bin/prepotente-backup upload";
      StateDirectory = "prepotente-proton";
      StateDirectoryMode = "0700";
      UMask = "0077";
      PrivateTmp = true;
      ProtectSystem = "strict";
      ProtectHome = true;
      NoNewPrivileges = true;
      RestrictSUIDSGID = true;
      TimeoutStartSec = "12h";
      Nice = 10;
    };
  };
  # Manual only: neither service is wanted at boot and no timer is defined.
}
