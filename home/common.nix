{
  lib,
  pkgs,
  nixvim-config,
  nixvimPackage,
  ...
}:

{
  imports = [
    ./programs/terminal.nix
    ./programs/tmux.nix
  ];

  _module.args.nixvimPackage =
    lib.mkDefault
      nixvim-config.packages.${pkgs.stdenv.hostPlatform.system}.default;

  # Common packages for both desktop and server
  home.packages = with pkgs; [
    nixvimPackage

    # Basic system tools
    vim
    wget
    fastfetch

    # Archives
    zip
    unzip

    # Terminal utilities
    ripgrep # recursively searches directories for a regex pattern
    dust
    yazi
    lsd
    isd
    duf

    # Development tools
    gcc
    gnumake
    nodejs_22 # for copilot
    protobuf
    gdb

    # AI
    codex
    herdr

    # System monitoring
    iotop # io monitoring
    iftop # network monitoring
    strace # system call monitoring
    ltrace # library call monitoring
    lsof # list open files
    sysstat
    lm_sensors # for `sensors` command
    ethtool
    pciutils # lspci
    usbutils # lsusb
    psmisc # killall/pstree/prtstat/fuser/...
    btop

    # Nix related
    nix-output-monitor
    nvd
    nixpkgs-fmt
    nixfmt
    devenv

    # Productivity
    glow # markdown previewer in terminal

    # Misc
    cowsay
    file
    which
    tree

    # VPN
    proton-vpn-cli
  ];

  programs.git = {
    enable = true;
    signing.format = null;
    settings = {
      gpg.format = "ssh";
      user.signingkey = "~/.ssh/id_ed25519.pub";
      commit.gpgsign = true;
      alias = {
        lg = "log --graph --pretty=format:'%Cred%h%Creset -%C(yellow)%d%Creset %s %Cgreen(%cr) %C(bold blue)<%an>%Creset' --abbrev-commit --topo-order --date=relative";
      };
      push = {
        autoSetupRemote = true;
      };
    };
  };

  # Common programs (no theming for server)
  programs = {
    btop.enable = true;
    difftastic = {
      enable = true;
      git.enable = true;
    };
  };

  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };

  # configuration is compatible with. This helps avoid breakage
  # when a new home Manager release introduces backwards
  # incompatible changes.
  #
  # You can update home Manager without changing this value. See
  # the home Manager release notes for a list of state version
  # changes in each release.
  home.stateVersion = "23.05";

  # Let home Manager install and manage itself.
  programs.home-manager.enable = true;
}
