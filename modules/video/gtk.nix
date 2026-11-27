{
  flake.modules.homeManager.gtk =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (config.catppuccin) flavor accent;
      theme = pkgs.callPackage ../../packages/catppuccin-gtk.nix { inherit flavor accent; };
    in
    lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
      gtk = {
        enable = true;
        colorScheme = if flavor == "latte" then "light" else "dark";
        theme = {
          name = "catppuccin-${flavor}-${accent}-standard";
          package = theme;
        };
        gtk4.theme = {
          name = "catppuccin-${flavor}-${accent}-standard";
          package = theme;
        };
      };
    };
}
