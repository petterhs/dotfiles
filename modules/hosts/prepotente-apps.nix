{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  ready = "/var/lib/prepotente-apps-ready";
in
{
  imports = [
    inputs.family-recipe-importer.nixosModules.default
    ../homelab/music-assistant
  ];
  services.mealie = {
    enable = true;
    listenAddress = "0.0.0.0";
    port = 9000;
    openFirewall = true;
    settings = {
      BASE_URL = "http://mealie.lab.hoem.tech";
      ALLOW_SIGNUP = "false";
    };
  };
  sops.secrets."family-recipe-importer.env" = {
    sopsFile = ../../secrets/prepotente.yaml;
    key = "family_recipe_importer_env";
    path = "/run/secrets/family-recipe-importer.env";
    owner = "root";
    group = "root";
    mode = "0400";
    restartUnits = [
      "family-recipe-importer-queue.service"
      "family-recipe-importer-worker.service"
    ];
  };
  services.familyRecipeImporter = {
    enable = true;
    host = "0.0.0.0";
    port = 8088;
    environmentFile = config.sops.secrets."family-recipe-importer.env".path;
    openFirewall = true;
  };
  systemd.services.music-assistant = {
    unitConfig.ConditionPathExists = ready;
    serviceConfig.StateDirectoryMode = "0700";
  };
  systemd.services.mealie = {
    unitConfig.ConditionPathExists = ready;
    serviceConfig.StateDirectoryMode = "0700";
  };
  systemd.services.family-recipe-importer-queue = {
    unitConfig.ConditionPathExists = ready;
    serviceConfig.StateDirectoryMode = "0700";
  };
  users.groups.recipe-worker = { };
  users.users.recipe-worker = {
    isSystemUser = true;
    group = "recipe-worker";
    home = "/var/lib/recipe-worker";
  };
  systemd.services.family-recipe-importer-worker = {
    description = "Recipe video transcription and OCR worker";
    wantedBy = [ "multi-user.target" ];
    requires = [ "family-recipe-importer-queue.service" ];
    after = [
      "family-recipe-importer-queue.service"
      "network-online.target"
    ];
    wants = [ "network-online.target" ];
    unitConfig.ConditionPathExists = ready;
    environment = {
      WHISPER_MODEL = "base";
      XDG_CACHE_HOME = "/var/cache/recipe-worker";
      OMP_NUM_THREADS = "2";
      MKL_NUM_THREADS = "2";
    };
    serviceConfig = {
      ExecStart = "${config.services.familyRecipeImporter.package}/bin/recipe-video-worker --queue http://127.0.0.1:8088 --worker-id prepotente --poll-interval 60";
      EnvironmentFile = config.sops.secrets."family-recipe-importer.env".path;
      User = "recipe-worker";
      Group = "recipe-worker";
      StateDirectory = "recipe-worker";
      StateDirectoryMode = "0700";
      CacheDirectory = "recipe-worker";
      CacheDirectoryMode = "0700";
      WorkingDirectory = "/var/lib/recipe-worker";
      Restart = "on-failure";
      RestartSec = 15;
      Nice = 10;
      CPUQuota = "200%";
      MemoryHigh = "2G";
      MemoryMax = "3G";
      UMask = "0077";
      NoNewPrivileges = true;
      PrivateTmp = true;
      PrivateDevices = true;
      ProtectSystem = "strict";
      ProtectHome = true;
      ProtectKernelTunables = true;
      ProtectKernelModules = true;
      ProtectControlGroups = true;
      RestrictSUIDSGID = true;
    };
  };
  networking.firewall.allowedTCPPorts = [ 8927 ]; # Sendspin
  networking.firewall.allowedUDPPorts = [ 5353 ]; # MA's mDNS discovery
}
