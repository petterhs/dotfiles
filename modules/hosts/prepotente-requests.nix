{ ... }:
{
  services.seerr = {
    enable = true;
    stateRevision = 1;
    openFirewall = false;
  };
  systemd.services.seerr = {
    environment.HOST = "127.0.0.1";
    serviceConfig = {
      StateDirectoryMode = "0700";
      MemoryHigh = "768M";
      MemoryMax = "1536M";
    };
  };
}
