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
      ALLOW_SIGNUP = "true";
    };
  };
  sops.secrets."family-recipe-importer.env" = {
    sopsFile = ../../secrets/prepotente.yaml;
    key = "family_recipe_importer_env";
    path = "/run/secrets/family-recipe-importer.env";
    owner = "root";
    group = "root";
    mode = "0400";
    restartUnits = [ "family-recipe-importer-queue.service" ];
  };
  services.familyRecipeImporter = {
    enable = true;
    host = "0.0.0.0";
    port = 8088;
    environmentFile = config.sops.secrets."family-recipe-importer.env".path;
    openFirewall = true;
  };
  systemd.services = lib.genAttrs [ "music-assistant" "mealie" "family-recipe-importer-queue" ] (_: {
    unitConfig.ConditionPathExists = ready;
    serviceConfig.StateDirectoryMode = "0700";
  });
  networking.firewall.allowedTCPPorts = [ 8927 ]; # Sendspin
  networking.firewall.allowedUDPPorts = [ 5353 ]; # MA's mDNS discovery
}
