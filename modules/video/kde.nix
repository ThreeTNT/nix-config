{
  # catppuccin colour scheme for KDE/Qt apps (dolphin etc.)
  flake.modules.homeManager.kde-colors =
    {
      pkgs,
      config,
      lib,
      ...
    }:
    let
      inherit (config.catppuccin) flavor accent;
      theme = pkgs.callPackage ../../packages/catppuccin-kde.nix { inherit flavor; };
      file-nm = "Catppuccin${lib.toSentenceCase flavor}${lib.toSentenceCase accent}.colors";
    in
    {
      xdg.dataFile."color-schemes/${file-nm}".source = "${theme}/share/color-schemes/${file-nm}";
    };
}
