{
  config,
  pkgs,
  lib,
  ...
}:
let
  # SLZB-MR4U Thread RCP exposed as Spinel-over-TCP (SLZB-OS). Upstream otbr-agent only
  # implements spinel+hdlc+uart / spi / vendor — not spinel+tcp — so we mirror the HA OTBR
  # add-on approach: socat connects TCP to a local PTY otbr-agent opens as a serial device.
  slzbThread = {
    host = "192.168.68.60";
    port = 6638;
  };
  chipOtaProvider = pkgs.callPackage ./chip-ota-provider.nix { };
in
{
  dotfiles.workarounds.matter-paa-certificates = {
    description = "Matter Server 8.1.2 can stall during startup when cryptography rejects a downloaded PAA certificate; a local patch skips unparseable entries.";
    since = "2026-11-27";
    upstream = "https://github.com/NixOS/nixpkgs/issues/557643";
    files = [
      "modules/homelab/matter/matter.nix"
      "modules/homelab/matter/skip-invalid-paa-certificates.patch"
    ];
    removeWhen = "The upstream package handles rejected PAA certificates without aborting startup. Remove the package override, patch file, and this entry together; verify startup after a reboot and a successful response from port 5580 /info. Keep the API readiness check unless upstream provides equivalent detection.";
  };

  dotfiles.workarounds.matter-ota-provider = {
    description = "The native Python Matter Server package omits chip-ota-provider-app, so device firmware updates fail. Supply the official provider binary on the service PATH.";
    since = "2026-11-27";
    upstream = "https://github.com/NixOS/nixpkgs/issues/528763";
    files = [
      "modules/homelab/matter/matter.nix"
      "modules/homelab/matter/chip-ota-provider.nix"
    ];
    removeWhen = "The upstream Matter Server package supplies a working OTA provider. Remove the local package, service PATH addition, and this entry together; verify that a device firmware update can start and complete. Until then, review the provider version when updating Python Matter Server.";
  };

  services.matter-server = {
    enable = true;
    # Newer cryptography rejects malformed certificates in the upstream PAA
    # registry. Skip those entries without changing certificate verification.
    package = pkgs.python-matter-server.overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ [ ./skip-invalid-paa-certificates.patch ];
    });
  };

  systemd.services.matter-server = {
    path = [ chipOtaProvider ];
    # Startup exceptions can leave the event loop alive without an API socket.
    # Hold startup until the API responds so systemd can restart a stuck process.
    postStart = ''
      until ${lib.getExe pkgs.curl} --fail --silent --max-time 2 \
        http://127.0.0.1:${toString config.services.matter-server.port}/info >/dev/null; do
        sleep 2
      done
    '';
    serviceConfig = {
      Restart = "on-failure";
      RestartSec = 10;
      TimeoutStartSec = 300;
    };
  };

  services.openthread-border-router = {
    enable = true;

    # littleboy interfaces seen in hardware config: eno1, wlo2
    backboneInterfaces = [ "eno1" ];

    radio.url = "spinel+hdlc+uart:///run/otbr-spinel-proxy/spinel?uart-baudrate=460800";

    web = {
      enable = true;
      listenAddress = "127.0.0.1";
      listenPort = 8094;
    };

    rest = {
      listenAddress = "0.0.0.0";
      listenPort = 8081;
    };
  };

  networking.firewall.allowedTCPPorts = [ 8081 ];
  # The OTA provider uses --secured-device-port 0, so Linux allocates a port
  # from littleboy's ip_local_port_range (32768-60999). Devices initiate the
  # connection to that port; allow it only on the local Thread interface.
  networking.firewall.interfaces.${config.services.openthread-border-router.interfaceName}.allowedUDPPortRanges =
    [
      {
        from = 32768;
        to = 60999;
      }
    ];

  systemd.services.otbr-spinel-tcp-proxy = {
    description = "TCP → PTY bridge for SLZB Thread RCP (otbr-agent)";
    wantedBy = [ "multi-user.target" ];
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];
    before = [ "otbr-agent.service" ];
    # Bring the agent back after a radio outage and a successful proxy reconnect.
    upholds = [ "otbr-agent.service" ];
    postStart = ''
      # Type=exec alone does not wait for socat to create the serial device.
      while [ ! -c /run/otbr-spinel-proxy/spinel ]; do
        sleep 0.1
      done
    '';
    serviceConfig = {
      Type = "exec";
      RuntimeDirectory = "otbr-spinel-proxy";
      Restart = "on-failure";
      RestartSec = 10;
      TimeoutStartSec = 20;
      # Open TCP first so the PTY only appears once the radio is reachable.
      ExecStart = "${lib.getExe pkgs.socat} TCP4:${slzbThread.host}:${toString slzbThread.port},connect-timeout=10 pty,raw,echo=0,link=/run/otbr-spinel-proxy/spinel";
    };
  };

  systemd.services.otbr-agent = {
    requires = [ "otbr-spinel-tcp-proxy.service" ];
    bindsTo = [ "otbr-spinel-tcp-proxy.service" ];
    after = [ "otbr-spinel-tcp-proxy.service" ];
  };
}
