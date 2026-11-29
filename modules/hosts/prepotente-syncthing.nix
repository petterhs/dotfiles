{ ... }:
{
  services.syncthing = {
    enable = true;
    user = "petter";
    group = "users";
    dataDir = "/home/petter";
    configDir = "/home/petter/.config/syncthing";
    databaseDir = "/home/petter/.config/syncthing";
    guiAddress = "127.0.0.1:8384";
    openDefaultPorts = true;
    # Retain the peers/folders from the copied service identity and GUI config.
    overrideDevices = false;
    overrideFolders = false;
  };
  systemd.services.syncthing = {
    requires = [ "prepotente-storage-ready.service" ];
    bindsTo = [ "prepotente-storage-ready.service" ];
    after = [ "prepotente-storage-ready.service" ];
    unitConfig.ConditionPathExists = "/home/petter/.config/syncthing/key.pem";
  };
  # GUI authentication is configured in its private copied state. Keep the
  # backend on loopback and serve its existing hostname through Caddy.
  services.caddy.virtualHosts."http://syncthing.lab.hoem.tech".extraConfig = ''
    reverse_proxy 127.0.0.1:8384 {
      header_up Host 127.0.0.1
    }
  '';
  # Transfer/discovery ports are opened by openDefaultPorts above.
}
