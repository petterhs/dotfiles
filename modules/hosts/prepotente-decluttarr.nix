{ pkgs, lib, ... }:
let
  package = pkgs.callPackage ../../pkgs/decluttarr { };
  settings = pkgs.writeText "decluttarr-config.yaml" (
    builtins.toJSON {
      general = {
        log_level = "INFO";
        test_run = true;
        timer = 10;
      };
      jobs = {
        remove_failed_downloads = { };
        remove_stalled = { };
      };
      instances = {
        sonarr = [
          {
            base_url = "http://127.0.0.1:8989";
          }
        ];
        radarr = [
          {
            base_url = "http://127.0.0.1:7878";
          }
        ];
      };
    }
  );
  credentials = pkgs.writeText "decluttarr-credentials.py" ''
    import json
    import os
    from pathlib import Path
    import xml.etree.ElementTree as ET
    settings = json.loads(Path("${settings}").read_text())
    for app in ("sonarr", "radarr"):
        value = ET.parse(Path(os.environ["CREDENTIALS_DIRECTORY"]) / (app + ".xml")).findtext("ApiKey")
        if not value or not value.strip():
            raise SystemExit("Missing API key for " + app)
        settings["instances"][app][0]["api_key"] = value.strip()
    path = Path("/run/decluttarr/config.yaml")
    path.write_text(json.dumps(settings))
    path.chmod(0o400)
  '';
in
{
  systemd.services.decluttarr = {
    description = "Decluttarr download monitoring (dry run: no removal)";
    wantedBy = [ "multi-user.target" ];
    requires = [
      "sonarr.service"
      "radarr.service"
    ];
    after = [
      "sonarr.service"
      "radarr.service"
    ];
    unitConfig.ConditionPathExists = "/var/lib/prepotente-media-ready";
    preStart = ''
      mkdir -p config
      ${pkgs.python3}/bin/python ${credentials}
      ln -sfn /run/decluttarr/config.yaml config/config.yaml
    '';
    serviceConfig = {
      ExecStart = lib.getExe package;
      LoadCredential = [
        "sonarr.xml:/mediaconfs/sonarr/config.xml"
        "radarr.xml:/mediaconfs/radarr/config.xml"
      ];
      DynamicUser = true;
      StateDirectory = "decluttarr";
      StateDirectoryMode = "0700";
      RuntimeDirectory = "decluttarr";
      RuntimeDirectoryMode = "0700";
      WorkingDirectory = "/var/lib/decluttarr";
      Restart = "on-failure";
      RestartSec = 30;
      UMask = "0077";
      MemoryMax = "512M";
      Nice = 10;
      NoNewPrivileges = true;
      PrivateTmp = true;
      PrivateDevices = true;
      ProtectHome = true;
      ProtectSystem = "strict";
    };
  };
}
