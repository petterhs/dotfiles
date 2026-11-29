# tank was created by scripts/create-prepotente-storage.sh after the disk checks.
{
  lib,
  pkgs,
  utils,
  ...
}:
let
  datasets = {
    "/srv/storage" = "tank";
    "/srv/storage/media" = "tank/media";
    "/srv/storage/immich" = "tank/immich";
    "/srv/storage/frigate" = "tank/frigate";
  };
  mountUnits = map (path: "${utils.escapeSystemdPath path}.mount") (builtins.attrNames datasets);
  storageCheck = pkgs.writeShellScriptBin "prepotente-storage-check" (
    ''
      set -euo pipefail
    ''
    + lib.concatStringsSep "\n" (
      lib.mapAttrsToList (path: dataset: ''
        if [[ "$(${pkgs.util-linux}/bin/findmnt -rn -M ${lib.escapeShellArg path} -o SOURCE,FSTYPE)" != ${lib.escapeShellArg "${dataset} zfs"} ]]; then
          echo ${lib.escapeShellArg "Storage unavailable: ${path} must mount ZFS dataset ${dataset}."} >&2
          exit 1
        fi
      '') datasets
    )
    + ''
      echo 'All prepotente storage datasets are mounted correctly.'
    ''
  );
in
{
  # Keep this ID stable for this host; never copy it to a second running host.
  networking.hostId = "026ce7c1";
  boot.supportedFilesystems = [ "zfs" ];
  boot.zfs.forceImportRoot = false;
  boot.zfs.forceImportAll = false;

  # Leave memory for the application databases and media services (16 GiB RAM).
  boot.extraModprobeConfig = ''
    options zfs zfs_arc_max=2147483648
  '';

  # NixOS derives tank's import service from these legacy dataset mounts.
  # The SSD system can boot if the HDD is missing; storage readiness must fail.
  fileSystems = lib.mapAttrs (path: dataset: {
    device = dataset;
    fsType = "zfs";
    options = [ "nofail" ];
    depends = lib.optional (path != "/srv/storage") "/srv/storage";
  }) datasets;

  services.zfs.autoScrub = {
    enable = true;
    pools = [ "tank" ];
    interval = "monthly";
  };

  environment.systemPackages = [ storageCheck ];
  systemd.services.prepotente-storage-ready = {
    description = "Verify prepotente ZFS dataset mounts";
    wantedBy = [ "multi-user.target" ];
    requires = mountUnits;
    bindsTo = mountUnits;
    after = mountUnits;
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = lib.getExe storageCheck;
    };
  };
  # When adding data consumers, bind/order them after the readiness service
  # (or their individual dataset mounts). Merely enabling this check does not
  # protect an unrelated service. Copy scripts must also check mounts first.
}
