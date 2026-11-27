{
  flake.modules.homeManager.cursors = { pkgs, ... }: {
    # Set directly rather than via catppuccin.cursors so this module doesn't depend on
    # the catppuccin home-manager module being imported. dots/niri/config.kdl names
    # this theme, so keep the two in sync.
    home.pointerCursor = {
      name = "catppuccin-mocha-mauve-cursors";
      package = pkgs.catppuccin-cursors.mochaMauve;
      size = 28;
      gtk.enable = true;
      x11.enable = true;
    };
  };
}
