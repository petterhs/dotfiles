{ lib, pkgs, ... }:
{
  imports = [ ../homelab/immich ];
  services.immich = {
    mediaLocation = "/srv/storage/immich";
    accelerationDevices = [ "/dev/dri/renderD128" ];
    machine-learning.environment = {
      MACHINE_LEARNING_MODEL_TTL = "300";
      MACHINE_LEARNING_MODEL_INTER_OP_THREADS = "1";
      MACHINE_LEARNING_MODEL_INTRA_OP_THREADS = "2";
    };
  };
  # Ownership is set only after verification, never on an unmounted SSD path.
  systemd.services.immich-storage = {
    requires = [ "prepotente-storage-ready.service" ];
    bindsTo = [ "prepotente-storage-ready.service" ];
    after = [ "prepotente-storage-ready.service" ];
    before = [ "immich-server.service" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${pkgs.coreutils}/bin/install -d -m 0700 -o immich -g immich /srv/storage/immich";
    };
  };
  systemd.services.immich-server = {
    requires = [
      "immich-storage.service"
      "prepotente-storage-ready.service"
    ];
    bindsTo = [ "prepotente-storage-ready.service" ];
    after = [
      "immich-storage.service"
      "prepotente-storage-ready.service"
    ];
  };
  systemd.services.immich-machine-learning = {
    requires = [ "prepotente-storage-ready.service" ];
    bindsTo = [ "prepotente-storage-ready.service" ];
    after = [ "prepotente-storage-ready.service" ];
  };
  systemd.slices.system-immich.sliceConfig = {
    MemoryHigh = "4G";
    MemoryMax = "6G";
    CPUQuota = "400%";
    CPUWeight = 50;
  };
}
