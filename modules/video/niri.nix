{ inputs, ... }:
{
  flake.modules.nixos.niri = { pkgs, ... }: {
    nixpkgs.overlays = [
      inputs.niri-nix.overlays.niri
    ];

    programs.niri = {
      enable = true;
      package = inputs.niri-nix.packages.${pkgs.stdenv.hostPlatform.system}.niri-unstable;
    };
  };

  flake.modules.homeManager.niri = { config, ... }: {
    xdg.configFile."niri/config.kdl".source =
      config.lib.file.mkOutOfStoreSymlink "${config.my.dots}/niri/config.kdl";
  };
}
