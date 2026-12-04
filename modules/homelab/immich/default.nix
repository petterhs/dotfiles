# The native module uses local PostgreSQL peer auth and a private Redis socket.
{ ... }:
{
  services.immich = {
    enable = true;
    host = "127.0.0.1";
    openFirewall = false;
  };
}
