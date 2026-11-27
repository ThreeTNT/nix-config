{
  flake.modules.nixos.fish = {
    programs.fish.enable = true;
  };

  flake.modules.darwin.fish = {
    programs.fish.enable = true;
  };

  flake.modules.homeManager.fish = { config, ... }: {
    # home-manager keeps generating config.fish: it carries the session vars and
    # the hooks other modules inject (starship, direnv, completions). lena's own
    # init lives in dots and is picked up from conf.d.
    programs.fish.enable = true;

    xdg.configFile."fish/conf.d/lena.fish".source =
      config.lib.file.mkOutOfStoreSymlink "${config.my.dots}/fish/conf.d/lena.fish";
  };
}
