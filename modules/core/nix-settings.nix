{ config, lib, ... }:
let
  nix-settings = config.flake.modules.generic.nix-settings;
in
{
  flake.modules.generic.nix-settings = {
    nixpkgs.config.allowUnfree = lib.mkDefault true;

    nix.settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      substituters = [
        "https://cache.nixos.org"
        "https://niri.cachix.org"
        "https://niri-epireyn.cachix.org"
      ];
      trusted-public-keys = [
        "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
        "niri.cachix.org-1:Wv0OmO7PsuocRKzfDoJ3mulSl7Z6oezYhGhR+3W2964="
        "niri-epireyn.cachix.org-1:tlVyFN7CtsDT+ZcLPS+ekFWeT1X6X4OqvWqbBMyIzFA="
      ];
    };

  };

  flake.modules.nixos = {
    imports = [ nix-settings ];
  };
  flake.modules.darwin = {
    imports = [ nix-settings ];
  };
}
