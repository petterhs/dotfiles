{
  config,
  lib,
  pkgs,
  ...
}:
let
  media = "/srv/storage/media";
  storage = "prepotente-extra-media-storage.service";
  hostUdev = pkgs.writeTextFile {
    name = "arm-host-udev.sh";
    executable = true;
    text = ''
      #!/bin/sh
      set -eu
      # Keep the host kernel names used by libudev/MakeMKV. Their sg number
      # can change at boot, so do not map an arbitrary device to sg0.
      link_device() {
        kind="$1"
        device="$2"
        major_hex=$(stat -c %t "$device")
        minor_hex=$(stat -c %T "$device")
        canonical=$(readlink -f "/sys/dev/$kind/$((0x$major_hex)):$((0x$minor_hex))")
        name="''${canonical##*/}"
        case "$kind:$name" in
          block:sr[0-9]*|char:sg[0-9]*) ;;
          *) echo 'Unexpected optical device identity' >&2; exit 1 ;;
        esac
        ln -sfn "$device" "/dev/$name"
      }
      link_device block /dev/arm-optical
      link_device char /dev/arm-optical-generic
      echo 'Optical disc events are handled by the host arm-disc service.'
    '';
  };
  protectedProxy = port: ''
    basic_auth {
      petter {$HOMELAB_ADMIN_PASSWORD_HASH}
    }
    reverse_proxy 127.0.0.1:${toString port}
  '';
in
{
  dotfiles.workarounds.arm-host-udev = {
    since = "2026-11-30";
    description = "ARM's container expects its own udev and privileged mode. Use host disc events, disable container udev startup, and expose only the identified optical devices.";
    upstream = "https://github.com/automatic-ripping-machine/automatic-ripping-machine/wiki/docker";
    files = [ "modules/hosts/prepotente-extra-media.nix" ];
    removeWhen = "Upstream supports reliable disc detection with limited device access and no privileged mode; verify audio CD/DVD ripping and single job creation after reconnect/reboot before removing the host bridge.";
  };
  # Stable, dedicated container identities; neither has Docker access.
  users.users.pinchflat = {
    isSystemUser = true;
    uid = 2002;
    group = "media";
  };
  users.users.arm = {
    isSystemUser = true;
    uid = 2003;
    group = "media";
  };
  sops.secrets.pinchflat-env = {
    sopsFile = ../../secrets/prepotente.yaml;
    key = "pinchflat_env";
    restartUnits = [ "docker-pinchflat-ngx.service" ];
  };
  sops.secrets.homelab-admin-env = {
    sopsFile = ../../secrets/prepotente.yaml;
    key = "homelab_admin_env";
    restartUnits = [ "caddy.service" ];
  };
  services.caddy.environmentFile = config.sops.secrets.homelab-admin-env.path;
  services.caddy.virtualHosts = {
    "http://pinchflat.lab.hoem.tech".extraConfig = "reverse_proxy 127.0.0.1:8945";
    "http://maintainerr.lab.hoem.tech".extraConfig = protectedProxy 6246;
    "http://arm.lab.hoem.tech".extraConfig = protectedProxy 8180;
  };
  systemd.tmpfiles.rules = [
    "d /var/lib/pinchflat-ngx 0700 pinchflat media -"
    "d /var/lib/arm 0700 arm media -"
    "d /var/lib/arm/home 0700 arm media -"
    "d /var/lib/arm/config 0700 arm media -"
    "d /var/lib/arm/logs 0700 arm media -"
  ];
  virtualisation.oci-containers = {
    backend = "docker";
    containers.pinchflat-ngx = {
      # Upstream fork 2026.11.3, pinned multi-platform image manifest.
      image = "ghcr.io/thebadfella/pinchflat-ngx@sha256:1836ed78d46ea99755316e2cf9e5c401af04431e6fbbac779171ae397f5db717";
      ports = [ "127.0.0.1:8945:8945" ];
      environment = {
        TZ = "Europe/Oslo";
        PUID = "2002";
        PGID = "2000";
        UMASK = "007";
      };
      environmentFiles = [ config.sops.secrets.pinchflat-env.path ];
      volumes = [
        "/var/lib/pinchflat-ngx:/config"
        "${media}/YouTube:/downloads"
      ];
      extraOptions = [
        "--cpus=2"
        "--memory=2g"
        "--security-opt=no-new-privileges"
      ];
    };
    containers.arm = {
      # ARM 2.25.0. Only the identified USB optical drive is passed through.
      image = "automaticrippingmachine/automatic-ripping-machine@sha256:199d7d4f06a07e078f858f02c072b929c8ff8d42fd038d97e0fd4e0ffcc2a09b";
      # Start manually for initial setup, then on demand while ripping discs.
      autoStart = false;
      ports = [ "127.0.0.1:8180:8080" ];
      environment = {
        TZ = "Europe/Oslo";
        ARM_UID = "2003";
        ARM_GID = "2000";
      };
      volumes = [
        "/var/lib/arm/home:/home/arm"
        "/var/lib/arm/config:/etc/arm/config"
        "/var/lib/arm/logs:/home/arm/logs"
        "${media}/Rips/audio:/home/arm/music"
        "${media}/Rips/video:/home/arm/media"
        "/run/udev/data:/run/udev/data:ro"
        "${hostUdev}:/etc/my_init.d/start_udev.sh:ro"
      ];
      extraOptions = [
        "--device=/dev/arm-optical:/dev/arm-optical"
        "--device=/dev/arm-optical-generic:/dev/arm-optical-generic"
        "--cap-add=SYS_RAWIO"
        "--cpus=2"
        "--memory=3g"
      ];
    };
  };
  systemd.services =
    lib.genAttrs [ "docker-pinchflat-ngx" "docker-arm" ] (_: {
      requires = [ storage ];
      bindsTo = [ "prepotente-storage-ready.service" ];
      after = [ storage ];
    })
    // {
      docker-arm.preStart = lib.mkBefore ''
        # A switch reloads rules but existing optical nodes may not receive an
        # event. Reapply aliases without generating a disc-change/rip event.
        ${pkgs.systemd}/bin/udevadm trigger --action=add --subsystem-match=block --sysname-match='sr*'
        ${pkgs.systemd}/bin/udevadm trigger --action=add --subsystem-match=scsi_generic
        ${pkgs.systemd}/bin/udevadm settle
        test -b /dev/arm-optical
        test -c /dev/arm-optical-generic
      '';
      prepotente-extra-media-storage = {
        requires = [ "prepotente-storage-ready.service" ];
        bindsTo = [ "prepotente-storage-ready.service" ];
        after = [ "prepotente-storage-ready.service" ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
        };
        script = ''
          ${pkgs.coreutils}/bin/install -d -m 2770 -o pinchflat -g media ${media}/YouTube
          ${pkgs.coreutils}/bin/install -d -m 2770 -o arm -g media ${media}/Rips ${media}/Rips/video ${media}/Rips/audio
        '';
      };
      maintainerr = {
        description = "Maintainerr library rules (no rules configured automatically)";
        wantedBy = [ "multi-user.target" ];
        after = [ "network.target" ];
        environment = {
          DATA_DIR = "/var/lib/maintainerr";
          UI_HOSTNAME = "127.0.0.1";
        };
        serviceConfig = {
          ExecStart = lib.getExe pkgs.maintainerr;
          DynamicUser = true;
          StateDirectory = "maintainerr";
          StateDirectoryMode = "0700";
          WorkingDirectory = "/var/lib/maintainerr";
          Restart = "on-failure";
          MemoryHigh = "512M";
          MemoryMax = "1G";
          NoNewPrivileges = true;
          PrivateTmp = true;
          PrivateDevices = true;
          ProtectSystem = "strict";
          ProtectHome = true;
          UMask = "0077";
        };
      };
      "arm-disc@" = {
        description = "Rip inserted disc using the restricted ARM container";
        # The container is deliberately NOT started by a disc insertion.
        requisite = [ "docker-arm.service" ];
        after = [ "docker-arm.service" ];
        serviceConfig = {
          Type = "oneshot";
          ExecStart = "${pkgs.docker}/bin/docker exec --user arm arm python3 /opt/arm/arm/ripper/main.py -d %i";
          TimeoutStartSec = "infinity";
        };
      };
    };
  boot.kernelModules = [ "sg" ];
  services.udev.extraRules = ''
    SUBSYSTEM=="block", KERNEL=="sr*", ATTRS{serial}=="K0UQ5SB1101*", GROUP="media", MODE="0660", SYMLINK+="arm-optical"
    SUBSYSTEM=="scsi_generic", ATTRS{serial}=="K0UQ5SB1101*", GROUP="media", MODE="0660", SYMLINK+="arm-optical-generic"
    ACTION=="change", SUBSYSTEM=="block", KERNEL=="sr*", ATTRS{serial}=="K0UQ5SB1101*", ENV{ID_CDROM_MEDIA}=="1", ENV{ID_CDROM_MEDIA_STATE}!="blank", RUN+="${pkgs.systemd}/bin/systemctl --no-block start arm-disc@%k.service"
  '';
}
