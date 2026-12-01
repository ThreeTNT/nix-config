{
  flake.modules.homeManager.qt =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      home.packages = with pkgs; [
        qt6Packages.qt6ct
        qt6Packages.qt5compat
      ];

      qt = {
        enable = true;
        platformTheme.name = "qt6ct";
      }
      # follow the GTK icon theme (catppuccin Papirus, set in gtk.nix): quickshell/DMS and
      # other Qt apps look icons up through qt6ct, which has no theme of its own otherwise
      // lib.genAttrs [ "qt5ctSettings" "qt6ctSettings" ] (_: {
        Appearance.icon_theme = lib.mkIf (config.gtk.iconTheme != null) config.gtk.iconTheme.name;
      });

      home.sessionVariables.QT_QPA_PLATFORMTHEME = "qt6ct";
      home.sessionVariables.SAL_USE_VCLPLUGIN = "qt6";

      catppuccin.qt5ct = {
        enable = true;
        assertPlatformTheme = false;
      };
    };
}
