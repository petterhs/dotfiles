{ config, lib, ... }:
let
  activeWorkarounds = lib.filterAttrs (_: workaround: workaround.enable) config.dotfiles.workarounds;
in
{
  options.dotfiles.workarounds = lib.mkOption {
    default = { };
    description = ''
      Temporary patches, version pins, and compatibility overrides that need
      review. Declare entries beside their implementation; active entries emit
      NixOS evaluation warnings on every rebuild of the affected host.
    '';
    type = lib.types.attrsOf (
      lib.types.submodule {
        options = {
          enable = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Whether this workaround is active and should emit a reminder.";
          };
          description = lib.mkOption {
            type = lib.types.str;
            description = "The problem and the temporary change that works around it.";
          };
          since = lib.mkOption {
            type = lib.types.str;
            description = "Date the workaround was introduced, in YYYY-MM-DD format.";
          };
          upstream = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "Upstream issue, pull request, or release notes to check for a fix.";
          };
          files = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
            description = "Repository-relative files to review when removing the workaround.";
          };
          removeWhen = lib.mkOption {
            type = lib.types.str;
            description = "The condition and runtime checks required before removing the workaround.";
          };
        };
      }
    );
  };

  config.warnings = lib.mapAttrsToList (
    name: workaround:
    "Local workaround '${name}' (since ${workaround.since}): ${workaround.description}\n"
    + lib.optionalString (workaround.upstream != null) "  Upstream: ${workaround.upstream}\n"
    + lib.optionalString (
      workaround.files != [ ]
    ) "  Files: ${lib.concatStringsSep ", " workaround.files}\n"
    + "  Remove when: ${workaround.removeWhen}"
  ) activeWorkarounds;
}
