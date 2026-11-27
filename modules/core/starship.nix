{
  flake.modules.homeManager.starship = { config, pkgs, ... }: {
    programs.starship = {
      enable = true;
      enableFishIntegration = true;
      enableZshIntegration = false;
      enableBashIntegration = false;
      # settings left empty so home-manager doesn't write starship.toml itself
    };

    xdg.configFile."starship.toml".source =
      config.lib.file.mkOutOfStoreSymlink "${config.my.dots}/starship.toml";

    # the prompt uses Nerd Font glyphs
    home.packages = [ pkgs.nerd-fonts.jetbrains-mono ];
  };
}
