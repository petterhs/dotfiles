# Production Proton namespace with a dedicated host identity.
{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
{
  imports = [
    inputs.vpn-confinement.nixosModules.default
    ../common/workarounds.nix
  ];

  sops.secrets.proton-wireguard = {
    sopsFile = ../../secrets/prepotente.yaml;
    key = "proton_wireguard_conf";
    path = "/run/secrets/proton-wireguard";
    owner = "root";
    group = "root";
    mode = "0400";
  };

  vpnNamespaces.proton = {
    enable = true;
    wireguardConfigFile = config.sops.secrets.proton-wireguard.path;
    namespaceAddress = "192.168.15.1";
    bridgeAddress = "192.168.15.5";
    namespaceAddressIPv6 = "fd93:9701:1d00::2";
    bridgeAddressIPv6 = "fd93:9701:1d00::1";
    # The media module adds only the local Home Assistant webhook destination.
    allowedEgress = [ ];
    allowedIngress = [ ];
    portMappings = [ ];
  };
  systemd.services.proton = {
    wantedBy = [ "multi-user.target" ];
    # This host installs secrets during NixOS activation, not through a
    # sops-install-secrets service. Refuse startup if the runtime file is absent.
    preStart = ''
      test -r ${config.sops.secrets.proton-wireguard.path}
    '';
  };
  networking.networkmanager.unmanaged = [
    "interface-name:proton-br"
    "interface-name:veth-proton-br"
  ];
  # Required by OpenThread and the VPN namespace.
  boot.kernel.sysctl."net.ipv6.conf.all.forwarding" = lib.mkForce 1;
  environment.systemPackages = [
    pkgs.wireguard-tools
  ];

}
