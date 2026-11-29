{ lib, ... }:
{
  # generic: import as config.flake.modules.generic.nix-settings from nixos or darwin hosts
  flake.modules.generic.nix-settings = {
    nixpkgs.config.allowUnfree = lib.mkDefault true;
    # nixpkgs.config only covers the system's own pkgs; ad-hoc `nix-shell -p` / `nix run --impure nixpkgs#…`
    # evaluate a fresh nixpkgs that only sees this
    environment.variables.NIXPKGS_ALLOW_UNFREE = "1";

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
}
