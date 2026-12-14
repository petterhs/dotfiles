# travis — Raspberry Pi 4 Hermes host
{
  inputs,
  lib,
  pkgs,
  ...
}:
let
  nixvim = inputs.nixvim-config.packages.${pkgs.stdenv.hostPlatform.system}.default;
in
{
  networking.hostName = "travis";

  home-manager.users.petter._module.args.nixvimPackage = nixvim.extend {
    nixpkgs.pkgs = lib.mkForce (
      nixvim.config.nixpkgs.pkgs.appendOverlays [
        (final: prev: {
          vimPlugins = prev.vimPlugins.extend (
            _: plugins: {
              copilot-lua = plugins.copilot-lua.overrideAttrs (_: {
                src = final.fetchFromGitHub {
                  owner = "zbirenbaum";
                  repo = "copilot.lua";
                  rev = "cff29d14b2ff2c8d231ba47653fe2125f497053e"; # v3.0.0
                  hash = "sha256-lfma6pmMPVs4AOwkj69UoSI6Ue7RW4rOuwa1+G5UJ50=";
                };
              });
            }
          );
        })
      ]
    );
  };

  dotfiles.workarounds.travis-copilot-source = {
    since = "2026-12-14";
    description = "The Nixvim input's copilot.lua 3.0.0 archive hash mismatches. Fetch the verified release commit on travis.";
    upstream = "https://github.com/zbirenbaum/copilot.lua/releases/tag/v3.0.0";
    files = [
      "modules/hosts/travis.nix"
      "home/common.nix"
    ];
    removeWhen = "The Nixvim input builds its unmodified aarch64 package again. Remove the travis override and this reminder after a successful build.";
  };

  # Downstream linux-rpi from nixos-hardware is no longer on cache.nixos.org —
  # building it OOMs a 4GB Pi. Mainline is fine for headless Hermes + Tailscale.
  boot.kernelPackages = lib.mkForce pkgs.linuxPackages;

  # Absorb memory spikes if anything still builds locally
  zramSwap.enable = true;
  nix.settings = {
    max-jobs = 1;
    cores = 2;
  };

  # Travis-only outbound SSH identity; shared pub stays in authorizedKeys for login
  dotfiles.sshIdentity = {
    privateKeySopsKey = "travis_ssh_private_key";
    publicKeyPath = ../../secrets/travis_id_ed25519.pub;
    sopsFile = ../../secrets/travis.yaml;
  };

  users.users.petter = {
    isNormalUser = true;
    description = "petter";
    extraGroups = [
      "networkmanager"
      "wheel"
      "hermes"
    ];
  };

  # Remote nixos-rebuild from fatman: --target-host root@travis
  users.users.root.openssh.authorizedKeys.keyFiles = [
    ../../secrets/id_ed25519.pub
  ];

  environment.systemPackages = with pkgs; [
    git
    gh
    (python3.withPackages (ps: [
      ps.recipe-scrapers
    ]))
  ];

  nix.extraOptions = ''
    trusted-users = root petter
  '';

  # SSH + Tailscale only (Tailscale opens its own port)
  networking.firewall.allowedTCPPorts = [ 22 ];
}
