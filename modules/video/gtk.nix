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
      # Papirus with catppuccin folder colours. Without any icon theme only hicolor is
      # installed, so tray menus (blueman's DBusMenu, drawn by DMS/quickshell) asking for
      # stock names like edit-find-symbolic / help-about-symbolic render missing textures.
      # qt.nix points qt6ct at the same theme.
      catppuccin.gtk.icon.enable = true;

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
