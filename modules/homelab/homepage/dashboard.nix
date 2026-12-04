# Dashboard content, independent of host-specific reverse-proxy routing.
{ config, lib, ... }:
let
  base =
    if config.homelab.labDomain != null then config.homelab.labDomain else config.networking.hostName;
  url = path: "http://${path}";
  cloudUrl = config.services.nextcloud.settings."overwrite.cli.url" or (url "cloud.${base}");
in
{
  services.homepage-dashboard = {
    enable = true;
    listenPort = 8082;
    openFirewall = false;
    allowedHosts = "home.${base},127.0.0.1,localhost";

    services = [
      {
        "Cloud & Sync" = [
          {
            "Family Calendar" = {
              href = "${cloudUrl}/apps/calendar/";
              icon = "nextcloud-calendar";
              description = "Shared calendar & CalDAV";
            };
          }
          {
            "Nextcloud" = {
              href = cloudUrl;
              icon = "nextcloud";
              description = "Cloud storage";
            };
          }
          {
            "Syncthing" = {
              href = url "syncthing.${base}";
              icon = "syncthing";
              description = "File sync";
            };
          }
        ];
      }
      {
        "Downloads" = [
          {
            "qBittorrent" = {
              href = url "qb.${base}";
              icon = "qbittorrent";
              description = "Torrent client";
            };
          }
        ];
      }
      {
        "Smart Home" = [
          {
            "Home Assistant" = {
              href = url "hass.${base}";
              icon = "home-assistant";
              description = "Home automation";
            };
          }
          {
            "Zigbee2MQTT" = {
              href = url "z2m.${base}";
              icon = "zigbee2mqtt";
              description = "Zigbee bridge";
            };
          }
          {
            "OpenThread BR" = {
              href = url "otbr.${base}";
              icon = "router";
              description = "Thread border router";
            };
          }
        ];
      }
      {
        "Media" =
          lib.optionals config.services.immich.enable [
            {
              "Immich" = {
                href = url "immich.${base}";
                icon = "immich";
                description = "Photo & video backup";
              };
            }
          ]
          ++ [
            {
              "Jellyfin" = {
                href = url "jellyfin.${base}";
                icon = "jellyfin";
                description = "Movies & TV";
              };
            }
            {
              "Audiobookshelf" = {
                href = url "audiobookshelf.${base}";
                icon = "audiobookshelf";
                description = "Audiobooks";
              };
            }
            {
              "Calibre" = {
                href = url "calibre.${base}";
                icon = "calibre-web";
                description = "E-books";
              };
            }
            {
              "Music Assistant" = {
                href = url "music.${base}";
                icon = "music-assistant";
                description = "Music library";
              };
            }
          ];
      }
      {
        "*arr Stack" =
          lib.optionals config.services.seerr.enable [
            {
              "Seerr" = {
                href = url "seerr.${base}";
                icon = "seerr";
                description = "Movie & TV requests";
              };
            }
            {
              "Decluttarr" = {
                href = url "sonarr.${base}/activity/queue";
                icon = "decluttarr";
                description = "Queue monitor · dry run · opens Sonarr";
              };
            }
            {
              "Maintainerr" = {
                href = url "maintainerr.${base}";
                icon = "maintainerr";
                description = "Library cleanup · configure rules first";
              };
            }
            {
              "Pinchflat NGX" = {
                href = url "pinchflat.${base}";
                icon = "pinchflat";
                description = "YouTube subscriptions & downloads";
              };
            }
            {
              "Automatic Ripping Machine" = {
                href = url "arm.${base}";
                icon = "automatic-ripping-machine";
                description = "DVD/CD ripping · start on demand";
              };
            }
          ]
          ++ [
            {
              "Radarr" = {
                href = url "radarr.${base}";
                icon = "radarr";
                description = "Movies";
              };
            }
            {
              "Sonarr" = {
                href = url "sonarr.${base}";
                icon = "sonarr";
                description = "TV series";
              };
            }
            {
              "Prowlarr" = {
                href = url "prowlarr.${base}";
                icon = "prowlarr";
                description = "Indexer manager";
              };
            }
            {
              "Bazarr" = {
                href = url "bazarr.${base}";
                icon = "bazarr";
                description = "Subtitles";
              };
            }
            {
              "ReadMeABook" = {
                href = url "readmeabook.${base}";
                icon = "sh-readmeabook.svg";
                description = "Audiobook requests";
              };
            }
          ];
      }
      {
        "Food" = [
          {
            "Mealie" = {
              href = url "mealie.${base}";
              icon = "mealie";
              description = "Recipes & meal plans";
            };
          }
        ];
      }
    ];

    # Dark theme and layout for grouped sections
    settings = {
      theme = "dark";
      color = "slate";
      layout = {
        "Cloud & Sync" = {
          style = "row";
          columns = 4;
        };
        "Downloads" = {
          style = "row";
          columns = 4;
        };
        "Smart Home" = {
          style = "row";
          columns = 4;
        };
        "Media" = {
          style = "row";
          columns = 4;
        };
        "*arr Stack" = {
          style = "row";
          columns = 4;
        };
        "Food" = {
          style = "row";
          columns = 4;
        };
      };
    };

    # Catppuccin Mocha–inspired custom CSS (base, surface, text, accents)
    customCSS = ''
      :root {
        --ctp-rosewater: #f5e0dc;
        --ctp-flamingo: #f2cdcd;
        --ctp-pink: #f5c2e7;
        --ctp-mauve: #cba6f7;
        --ctp-red: #f38ba8;
        --ctp-maroon: #eba0ac;
        --ctp-peach: #fab387;
        --ctp-yellow: #f9e2af;
        --ctp-green: #a6e3a1;
        --ctp-teal: #94e2d5;
        --ctp-sky: #89dceb;
        --ctp-sapphire: #74c7ec;
        --ctp-blue: #89b4fa;
        --ctp-lavender: #b4befe;
        --ctp-text: #cdd6f4;
        --ctp-subtext1: #bac2de;
        --ctp-subtext0: #a6adc8;
        --ctp-overlay2: #9399b2;
        --ctp-overlay1: #7f849c;
        --ctp-overlay0: #6c7086;
        --ctp-surface2: #585b70;
        --ctp-surface1: #45475a;
        --ctp-surface0: #313244;
        --ctp-base: #1e1e2e;
        --ctp-mantle: #181825;
        --ctp-crust: #11111b;
      }
      [data-theme="dark"], .dark {
        --bg-primary: var(--ctp-base) !important;
        --bg-secondary: var(--ctp-mantle) !important;
        --bg-tertiary: var(--ctp-crust) !important;
        --text-primary: var(--ctp-text) !important;
        --text-secondary: var(--ctp-subtext1) !important;
        --accent: var(--ctp-blue) !important;
        --accent-hover: var(--ctp-sapphire) !important;
      }
      body { background-color: var(--ctp-base) !important; }
      [class*="bg-"].dark\\:bg-gray-800 { background-color: var(--ctp-surface0) !important; }
      [class*="bg-"].dark\\:bg-gray-900 { background-color: var(--ctp-mantle) !important; }
      .rounded-xl { border-radius: 12px; }
      a[class*="rounded"]:hover { background-color: var(--ctp-surface1) !important; }
      h1, h2, [class*="text-gray"] { color: var(--ctp-text) !important; }
      p, span[class*="text-gray"] { color: var(--ctp-subtext1) !important; }
    '';
  };
}
