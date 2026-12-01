{ config, ... }:
let
  hm = config.flake.modules.homeManager;

  # home-manager for lena, with what she gets on every machine (NixOS or darwin).
  # Hosts add their own modules via home-manager.users.lena.imports.
  shared = {
    home-manager = {
      useGlobalPkgs = true;
      useUserPackages = true;
      # existing files home-manager wants to manage get renamed, not fatal
      backupFileExtension = "hm-backup";
    };

    home-manager.users.lena = {
      imports = with hm; [
        options
        lena-secrets
        catppuccin
        fish
        starship
        git
        ssh
        direnv
        helix
        tmux
        btop
        fastfetch
      ];

      xdg.userDirs = {
        createDirectories = true;
      };

      home.sessionVariables.EDITOR = "hx";

      home.stateVersion = "26.11";
    };
  };
in
{
  flake.modules.nixos.lena-home = {
    imports = [ shared ];
    home-manager.users.lena.imports = [ hm.basic-utils ];
  };

  flake.modules.darwin.lena-home = shared;
}
