{
  # catppuccin.btop needs the catppuccin home-manager module (homeManager.catppuccin)
  flake.modules.homeManager.btop = {
    programs.btop.enable = true;
    catppuccin.btop.enable = true;
  };
}
