# Music Assistant service
{ pkgs, ... }:
{
  systemd.services.music-assistant = {
    path = [ pkgs.librespot-ma ];
    # Public Spotify app identifier; source builds do not bundle MA's shared ID.
    environment.MASS_APP_VAR_SPOTIFY_CLIENT_ID = "8c8066f927134369ad38f37edf1d28dd";
    # NetworkManager can finish startup before a usable LAN address exists.
    # Retry transient discovery failures instead of staying failed until reboot.
    serviceConfig = {
      Restart = "on-failure";
      RestartSec = 10;
    };
  };

  environment.systemPackages = with pkgs; [
    librespot-ma
  ];

  services.music-assistant = {
    enable = true;
    providers = [
      "audiobookshelf"
      "hass" # Home Assistant integration
      "hass_players" # Home Assistant media players
      "jellyfin"
      "radiobrowser" # Live radio, including NRK and P4
      "sendspin"
      "spotify" # Spotify music service
      "spotify_connect"
      "sonos" # Sonos speakers
      "sonos_s1"
    ];
  };

  # Firewall configuration
  networking.firewall.allowedTCPPorts = [
    8095
    8097
  ];
  networking.firewall.allowedUDPPorts = [
    8095
    8097
  ];
}
