{ pkgs, ... }:

{
  home.packages = [ pkgs.eza ];

  programs.bat.enable = true;
  programs.fzf.enable = true;

  # Keep the same prompt and aliases on desktops and servers.
  programs.starship = {
    enable = true;
    enableFishIntegration = true;
    # custom settings
    settings = {
      aws.disabled = true;
    };
  };

  programs.bash = {
    enable = true;
    enableCompletion = true;
    bashrcExtra = ''
      export PATH="$PATH:$HOME/bin:$HOME/.local/bin:$HOME/go/bin"
    '';

    shellAliases = {
      cat = "bat";
    };
  };

  programs.fish = {
    enable = true;
    interactiveShellInit = ''
      set fish_greeting # empty string to disable the welcome message
    '';
    shellAliases = {
      cat = "bat";
      ls = "eza -a";
      gs = "git status";
      cd = "z";
    };
  };

  programs.fd = {
    enable = true;
    hidden = true;
  };

  programs.zoxide = {
    enable = true;
    enableFishIntegration = true;
    enableBashIntegration = true;
  };

}
