{
  config,
  lib,
  pkgs,
  ...
}:
let
  httpsHost = "prepotente.tail3e8bb.ts.net";
  httpsUrl = "https://${httpsHost}";
in
{
  # Caddy obtains and renews this node's certificate from local tailscaled.
  # HTTPS Certificates must be enabled in the tailnet DNS settings. No Funnel.
  services.tailscale.permitCertUid = "caddy";
  services.nextcloud = {
    enable = true;
    package = pkgs.nextcloud35;
    extraApps = {
      inherit (config.services.nextcloud.package.packages.apps) calendar;
    };
    extraAppsEnable = true;
    hostName = "cloud.lab.hoem.tech";
    https = false;
    maxUploadSize = "512M";
    database.createLocally = true;
    config = {
      dbtype = "pgsql";
      dbhost = "/run/postgresql";
      dbname = "nextcloud";
      dbuser = "nextcloud";
    };
    settings = {
      trusted_domains = [
        "cloud.lab.hoem.tech"
        "lab.hoem.tech"
        "prepotente"
        httpsHost
      ];
      trusted_proxies = [
        "127.0.0.1"
        "::1"
      ];
      overwriteprotocol = "https";
      overwritehost = httpsHost;
      "overwrite.cli.url" = httpsUrl;
      default_phone_region = "NO";
    };
  };
  services.postgresql = {
    package = pkgs.postgresql_18;
    enableTCPIP = false;
    authentication = lib.mkForce ''
      local all all peer
      host all all 127.0.0.1/32 scram-sha-256
      host all all ::1/128 scram-sha-256
    '';
  };
  systemd.services =
    lib.genAttrs [ "nextcloud-setup" "nextcloud-update-db" "nextcloud-cron" "phpfpm-nextcloud" ]
      (_: {
        unitConfig.ConditionPathExists = "/var/lib/prepotente-nextcloud-ready";
      });
  services.nginx.virtualHosts."cloud.lab.hoem.tech".listen = [
    {
      addr = "127.0.0.1";
      port = 81;
    }
  ];
  services.caddy.virtualHosts = {
    "http://cloud.lab.hoem.tech".extraConfig = "redir ${httpsUrl}{uri} 308";
    "${httpsUrl}".extraConfig = ''
      tls {
        get_certificate tailscale
      }
      route {
        @outside not remote_ip 100.64.0.0/10 fd7a:115c:a1e0::/48 127.0.0.1 ::1
        respond @outside "Connect through Tailscale to access Nextcloud." 403
        redir /.well-known/carddav /remote.php/dav/ 301
        redir /.well-known/caldav /remote.php/dav/ 301
        reverse_proxy 127.0.0.1:81 {
          header_up Host cloud.lab.hoem.tech
        }
      }
    '';
  };
}
