{ config, lib, ... }:
let
  defaultSecrets = ../../secrets/prepotente-ha-mcp.yaml;
  secretsFile = config.homelab.haMcp.secretsFile;
in
{
  options.homelab.haMcp.secretsFile = lib.mkOption {
    type = lib.types.nullOr lib.types.path;
    default = if builtins.pathExists defaultSecrets then defaultSecrets else null;
    defaultText = lib.literalExpression "secrets/prepotente-ha-mcp.yaml if present";
    description = "Encrypted HA-MCP environment file; null disables the service.";
  };

  config = lib.mkIf (secretsFile != null) {
    sops.secrets.ha-mcp-env = {
      sopsFile = secretsFile;
      key = "environment";
      restartUnits = [ "docker-ha-mcp.service" ];
    };

    virtualisation.oci-containers.containers.ha-mcp = {
      # Upstream 9.4.0 release manifest.
      image = "ghcr.io/homeassistant-ai/ha-mcp@sha256:c06b7797a4d2901de84b70a4fca73d8ae585346e2c90b825749108a13a730291";
      cmd = [ "ha-mcp-web" ];
      environment = {
        HOMEASSISTANT_URL = "http://127.0.0.1:8123";
        MCP_HOST = "127.0.0.1";
        MCP_PORT = "8086";
        READ_ONLY_MODE = "true";
        HA_MCP_DISABLE_SETTINGS_UI = "1";
      };
      environmentFiles = [ config.sops.secrets.ha-mcp-env.path ];
      extraOptions = [
        "--network=host"
        "--cap-drop=ALL"
        "--security-opt=no-new-privileges"
      ];
    };

    systemd.services.docker-ha-mcp = {
      after = [ "home-assistant.service" ];
      wants = [ "home-assistant.service" ];
      unitConfig.ConditionPathExists = config.sops.secrets.ha-mcp-env.path;
    };
  };
}
